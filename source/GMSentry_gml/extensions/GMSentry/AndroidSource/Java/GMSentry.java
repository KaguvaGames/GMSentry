package ${YYAndroidPackageName};

import java.io.File;
import java.io.FileOutputStream;
import java.util.ArrayDeque;

import org.json.JSONArray;
import org.json.JSONObject;

/**
 * GMSentry on Android. Native crashes are caught in C++; this class adds what only Java sees: uncaught Java exceptions (of the system or of
 * another extension), and whether the player had left the game when it ended. It only writes files in the game's own folder.
 */
public class GMSentry extends GMSentryInternal {

    private static final int BREADCRUMBS = 100;

    private static String folder = "";              // "" = GMSentry is off
    private static String scope = "";
    private static final ArrayDeque<String> breadcrumbs = new ArrayDeque<>();
    private static Thread.UncaughtExceptionHandler before;
    private static boolean hooked;

    @Override public double __EXT_NATIVE____sentry_native_start(String where, double hang) {
        double result = super.__EXT_NATIVE____sentry_native_start(where, 0);    // no watch for a frozen game: Android stops it in the background
        synchronized (breadcrumbs) { folder = where; }
        if (!hooked) {
            hooked = true;
            before = Thread.getDefaultUncaughtExceptionHandler();
            Thread.setDefaultUncaughtExceptionHandler((thread, error) -> {
                try { report(thread, error); } catch (Throwable ignored) { }
                if (before != null) before.uncaughtException(thread, error);
            });
        }
        return result;
    }

    @Override public double __EXT_NATIVE____sentry_native_stop() {
        synchronized (breadcrumbs) { folder = ""; scope = ""; breadcrumbs.clear(); }
        return super.__EXT_NATIVE____sentry_native_stop();
    }

    @Override public double __EXT_NATIVE____sentry_native_scope(String json) {
        synchronized (breadcrumbs) { scope = json; }
        return super.__EXT_NATIVE____sentry_native_scope(json);
    }

    @Override public double __EXT_NATIVE____sentry_native_breadcrumb(String json) {
        synchronized (breadcrumbs) {
            if (breadcrumbs.size() >= BREADCRUMBS) breadcrumbs.removeFirst();
            breadcrumbs.addLast(json);
        }
        return super.__EXT_NATIVE____sentry_native_breadcrumb(json);
    }

    @Override public double __EXT_NATIVE____sentry_native_clear_breadcrumbs() {
        synchronized (breadcrumbs) { breadcrumbs.clear(); }
        return super.__EXT_NATIVE____sentry_native_clear_breadcrumbs();
    }

    @Override public double __EXT_NATIVE____sentry_native_crash(String kind) {
        if (!"java".equals(kind)) return super.__EXT_NATIVE____sentry_native_crash(kind);
        // on a thread of its own: GameMaker catches what an extension throws on the game's thread
        Thread t = new Thread(() -> { throw new IllegalStateException("GMSentry test crash in Java"); }, "GMSentryTest");
        t.start();
        try { t.join(3000); } catch (InterruptedException ignored) { }
        return 0;
    }

    @Override public void onPause() { away(true); }

    @Override public void onResume() { away(false); }

    private static void away(boolean gone) {
        String where;
        synchronized (breadcrumbs) { where = folder; }
        if (where.isEmpty()) return;
        File marker = new File(where, "background");
        try {
            if (gone) new FileOutputStream(marker).close();
            else marker.delete();
        } catch (Exception ignored) { }
    }

    private static void report(Thread thread, Throwable error) throws Exception {
        JSONArray crumbs = new JSONArray();
        String where, state;
        synchronized (breadcrumbs) {
            where = folder; state = scope;
            for (String b : breadcrumbs) crumbs.put(new JSONObject().put("message", b));
        }
        if (where.isEmpty()) return;
        // Sentry wants the first cause first, and in every stack the newest call last
        JSONArray values = new JSONArray();
        ArrayDeque<Throwable> chain = new ArrayDeque<>();
        for (Throwable t = error; t != null && chain.size() < 8 && !chain.contains(t); t = t.getCause()) chain.addFirst(t);
        for (Throwable t : chain) {
            StackTraceElement[] stack = t.getStackTrace();
            JSONArray frames = new JSONArray();
            for (int i = Math.min(stack.length, 100) - 1; i >= 0; i--) {
                String type = stack[i].getClassName();
                JSONObject f = new JSONObject().put("module", type).put("function", stack[i].getMethodName())
                    .put("in_app", !type.startsWith("java.") && !type.startsWith("android.") && !type.startsWith("com.android.") && !type.startsWith("dalvik."));
                if (stack[i].getFileName() != null) f.put("filename", stack[i].getFileName());
                if (stack[i].getLineNumber() > 0) f.put("lineno", stack[i].getLineNumber());
                frames.put(f);
            }
            values.put(new JSONObject().put("type", t.getClass().getName()).put("value", String.valueOf(t.getMessage()))
                .put("stacktrace", new JSONObject().put("frames", frames))
                .put("mechanism", new JSONObject().put("type", "UncaughtExceptionHandler").put("handled", false)));
        }
        JSONObject event = new JSONObject().put("platform", "java").put("level", "fatal").put("timestamp", System.currentTimeMillis() / 1000.0)
            .put("exception", new JSONObject().put("values", values)).put("breadcrumbs", crumbs)
            .put("extra", new JSONObject().put("gmsentry", state).put("java_thread", thread.getName()));
        byte[] body = event.toString().getBytes("UTF-8");
        byte[] head = ("{}\n{\"type\":\"event\",\"length\":" + body.length + "}\n").getBytes("UTF-8");
        File out = new File(where, "out"), part = new File(out, "java_" + System.currentTimeMillis() + ".part");
        out.mkdirs();
        try (FileOutputStream f = new FileOutputStream(part)) { f.write(head); f.write(body); f.write('\n'); f.getFD().sync(); }
        part.renameTo(new File(out, part.getName().replace(".part", ".envelope")));
    }
}
