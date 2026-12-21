#include "crash.h"

#define SENTRY_BUILD_STATIC 1
#include <sentry.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <mutex>
#include <stdexcept>
#include <system_error>

#if defined(_WIN32)
#include <windows.h>
#endif

namespace fs = std::filesystem;

namespace gmsentry
{
namespace
{

std::atomic<bool> g_running{false};
std::atomic<int> g_number{0};
std::mutex g_lock;      // guards g_out and g_marker against the threads of the phone's system
fs::path g_out;         // finished reports
fs::path g_marker;      // exists while the player is away
long long g_stamp = 0;

FILE* open_file(const fs::path& p, bool write)
{
#if defined(_WIN32)
    return _wfopen(p.c_str(), write ? L"wb" : L"rb");
#else
    return std::fopen(p.c_str(), write ? "wb" : "rb");
#endif
}

// sentry-native hands over a finished report: at a crash (while the game dies) or when it saw a frozen game
void take_envelope(sentry_envelope_t* envelope, void*)
{
    size_t size = 0;
    char* text = sentry_envelope_serialize(envelope, &size);
    if (text)
    {
        // a name of its own, and .part until it is complete
        const std::string name = "native_" + std::to_string(g_stamp) + "_" + std::to_string(++g_number);
        const fs::path part = g_out / (name + ".part");
        if (FILE* f = open_file(part, true))
        {
            const bool ok = std::fwrite(text, 1, size, f) == size;
            std::error_code ec;
            if (std::fclose(f) == 0 && ok) fs::rename(part, g_out / (name + ".envelope"), ec);
            else fs::remove(part, ec);
        }
        sentry_free(text);
    }
    sentry_envelope_free(envelope);
}

#if defined(_WIN32)
// GameMaker's runner catches a full stack by itself and shows a message box: sentry-native, which comes last, never sees it.
// A vectored handler comes first.
void* g_first = nullptr;
std::atomic<bool> g_full{false};
LONG WINAPI stack_is_full(EXCEPTION_POINTERS* what)
{
    if (what->ExceptionRecord->ExceptionCode == EXCEPTION_STACK_OVERFLOW && g_running && !g_full.exchange(true))
    {
        sentry_ucontext_t context{};
        context.exception_ptrs = *what;
        sentry_handle_exception(&context);
    }
    return EXCEPTION_CONTINUE_SEARCH;
}
#endif

int count_down(volatile int n) // fills the stack
{
    volatile char block[4096];
    block[0] = static_cast<char>(n);
    return n <= -1000000000 ? 0 : count_down(n - 1) + block[0];
}

} // namespace

int start(const std::string& folder, double hang_ms)
{
    if (g_running) return 0;
    std::error_code ec;
    const fs::path root = fs::u8path(folder);
    {
        std::lock_guard<std::mutex> hold(g_lock);
        g_out = root / "out";
        g_marker = root / "background";
        fs::create_directories(g_out, ec);
        if (ec) return -1;
        fs::remove(g_marker, ec);
        // reports a dying game could not finish
        for (fs::directory_iterator it(g_out, ec), end; !ec && it != end; it.increment(ec))
            if (it->path().extension() == ".part") { std::error_code gone; fs::remove(it->path(), gone); }
    }
    g_stamp = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch()).count();

    sentry_options_t* o = sentry_options_new();
    if (!o) return -2;
#if defined(_WIN32)
    sentry_options_set_database_pathw(o, (root / "db").c_str());
#else
    sentry_options_set_database_path(o, (root / "db").c_str());
#endif
    // a made-up address: this library never opens a connection, and the real one stays in GML
    sentry_options_set_dsn(o, "https://0@localhost/0");
    sentry_options_set_transport(o, sentry_transport_new(take_envelope));
    sentry_options_set_auto_session_tracking(o, 0);
    sentry_options_set_max_breadcrumbs(o, 100);
    sentry_options_set_symbolize_stacktraces(o, 1);
    if (hang_ms > 0)
    {
        sentry_options_set_enable_app_hang_tracking(o, 1);
        sentry_options_set_app_hang_timeout(o, static_cast<std::uint64_t>(hang_ms));
    }
    if (sentry_init(o) != 0) return -3;
#if defined(_WIN32)
    // room for the handler when the stack is full: only the thread that asks gets it, and this is the one GML runs on
    ULONG room = 256 * 1024;
    SetThreadStackGuarantee(&room);
    g_first = AddVectoredExceptionHandler(1, stack_is_full);
#endif
    g_running = true;
    apple_start();
    return 0;
}

void stop()
{
    if (!g_running.exchange(false)) return;
#if defined(_WIN32)
    if (g_first) RemoveVectoredExceptionHandler(g_first);
    g_first = nullptr;
#endif
    sentry_close();
}

bool running() { return g_running; }

void note(const char* key, const std::string& text)
{
    if (g_running) sentry_set_extra(key, sentry_value_new_string(text.c_str()));
}
void scope(const std::string& json) { note("gmsentry", json); }

void breadcrumb(const std::string& json)
{
    if (g_running) sentry_add_breadcrumb(sentry_value_new_breadcrumb(nullptr, json.c_str()));
}

// sentry-native can't forget breadcrumbs: this one tells the GML part to drop all before it
void clear_breadcrumbs() { breadcrumb("clear"); }

void beat()
{
    if (g_running) sentry_app_hang_heartbeat();
}

std::string next()
{
    std::error_code ec;
    if (g_out.empty()) return {};
    for (fs::directory_iterator it(g_out, ec), end; !ec && it != end; it.increment(ec))
        if (it->path().extension() == ".envelope") return it->path().u8string();
    return {};
}

bool was_background(const std::string& folder)
{
    std::error_code ec;
    return fs::exists(fs::u8path(folder) / "background", ec);
}

void set_background(bool away)
{
    std::lock_guard<std::mutex> hold(g_lock);
    if (g_marker.empty() || !g_running) return;
    std::error_code ec;
    if (!away) { fs::remove(g_marker, ec); return; }
    if (FILE* f = open_file(g_marker, true)) std::fclose(f);
}

std::string uuid()
{
    sentry_uuid_t id = sentry_uuid_new_v4();
    char text[37] = {};
    sentry_uuid_as_string(&id, text);
    std::string out;
    for (const char* c = text; *c; ++c) if (*c != '-') out += *c;
    return out;
}

const char* info() { return "sentry-native " SENTRY_SDK_VERSION; }

void crash(const std::string& kind)
{
    if (kind == "abort") std::abort();
    if (kind == "throw") throw std::runtime_error("GMSentry test crash");
    if (kind == "objc") { apple_crash(); return; }
    if (kind == "stack") { std::printf("%d\n", count_down(0)); return; }
    if (kind == "illegal")
    {
#if defined(_MSC_VER)
        RaiseException(EXCEPTION_ILLEGAL_INSTRUCTION, EXCEPTION_NONCONTINUABLE, 0, nullptr);
#else
        __builtin_trap();
#endif
    }
    volatile int* nothing = reinterpret_cast<volatile int*>(static_cast<std::uintptr_t>(0x10));
    *nothing = 1;
}

#if !defined(__APPLE__)
void apple_start() {}
void apple_crash() {}
#endif

} // namespace gmsentry
