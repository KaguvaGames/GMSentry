package ${YYAndroidPackageName};
import static com.gamemaker.ExtensionCore.ExtBridge.GMSentryBridge.*;
import java.lang.String;
import java.nio.ByteBuffer;

public class GMSentryInternal extends RunnerSocial {
    public double __EXT_NATIVE____sentry_native_start(String folder, double hang_ms)
    {
        return __EXT_JNI____sentry_native_start(folder, hang_ms);
    }
    public double __EXT_NATIVE____sentry_native_stop()
    {
        return __EXT_JNI____sentry_native_stop();
    }
    public double __EXT_NATIVE____sentry_native_scope(String json)
    {
        return __EXT_JNI____sentry_native_scope(json);
    }
    public double __EXT_NATIVE____sentry_native_breadcrumb(String json)
    {
        return __EXT_JNI____sentry_native_breadcrumb(json);
    }
    public double __EXT_NATIVE____sentry_native_clear_breadcrumbs()
    {
        return __EXT_JNI____sentry_native_clear_breadcrumbs();
    }
    public double __EXT_NATIVE____sentry_native_beat()
    {
        return __EXT_JNI____sentry_native_beat();
    }
    public String __EXT_NATIVE____sentry_native_next()
    {
        return __EXT_JNI____sentry_native_next();
    }
    public double __EXT_NATIVE____sentry_native_was_background(String folder)
    {
        return __EXT_JNI____sentry_native_was_background(folder);
    }
    public double __EXT_NATIVE____sentry_native_crash(String kind)
    {
        return __EXT_JNI____sentry_native_crash(kind);
    }
    public String __EXT_NATIVE____sentry_native_uuid()
    {
        return __EXT_JNI____sentry_native_uuid();
    }
    public String __EXT_NATIVE____sentry_native_info()
    {
        return __EXT_JNI____sentry_native_info();
    }
    public double __EXT_NATIVE____sentry_web_send(String url, String base64, double last)
    {
        return __EXT_JNI____sentry_web_send(url, base64, last);
    }
    public String __EXT_NATIVE____sentry_web_result(double id)
    {
        return __EXT_JNI____sentry_web_result(id);
    }
    public double __EXT_NATIVE____sentry_web_goodbye(String url, String text)
    {
        return __EXT_JNI____sentry_web_goodbye(url, text);
    }
}