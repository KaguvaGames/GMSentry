package com.gamemaker.ExtensionCore.ExtBridge;
import java.lang.String;
import java.nio.ByteBuffer;
import ${YYAndroidPackageName}.GMExtUtils;

public final class GMSentryBridge {
    static {
        // this is the extension lib name
        System.loadLibrary("GMSentry");
        nativeRegister();
    }
    // this registers the native functions on the C++ layer
    private static native void nativeRegister();

    public static String __EXT_JAVA__GetExtensionOption(String extName, String optName)
    {
        return GMExtUtils.GetExtensionOption(extName, optName);
    }

    public static native double __EXT_JNI____sentry_native_start(String folder, double hang_ms);
    public static native double __EXT_JNI____sentry_native_stop();
    public static native double __EXT_JNI____sentry_native_scope(String json);
    public static native double __EXT_JNI____sentry_native_breadcrumb(String json);
    public static native double __EXT_JNI____sentry_native_clear_breadcrumbs();
    public static native double __EXT_JNI____sentry_native_beat();
    public static native String __EXT_JNI____sentry_native_next();
    public static native double __EXT_JNI____sentry_native_was_background(String folder);
    public static native double __EXT_JNI____sentry_native_crash(String kind);
    public static native String __EXT_JNI____sentry_native_uuid();
    public static native String __EXT_JNI____sentry_native_info();
    public static native double __EXT_JNI____sentry_web_send(String url, String base64, double last);
    public static native String __EXT_JNI____sentry_web_result(double id);
    public static native double __EXT_JNI____sentry_web_goodbye(String url, String text);
}