package system;

#if (windows && cpp)
import lime.app.Application;
import lime.graphics.RenderContext;

// Standard Lime has a startup VSync flag, not a portable runtime setter.
// Change the actual Windows OpenGL swap interval on the rendering thread.
@:buildXml('
    <target id="haxe">
        <lib name="opengl32.lib" if="windows" />
    </target>
')
@:cppFileCode('
    #include <windows.h>
    #include <GL/gl.h>

    static bool hsValidWglProc(PROC proc) {
        INT_PTR address = reinterpret_cast<INT_PTR>(proc);
        return address != 0 && address != 1 && address != 2 &&
               address != 3 && address != -1;
    }

    // 0/1 = actual interval state, negative = unavailable.
    static int hsSetSwapInterval(bool enabled) {
        if (!wglGetCurrentContext()) return -1;

        typedef BOOL (WINAPI *SetInterval)(int);
        typedef int (WINAPI *GetInterval)(void);
        PROC setProc = wglGetProcAddress("wglSwapIntervalEXT");
        PROC getProc = wglGetProcAddress("wglGetSwapIntervalEXT");

        if (!hsValidWglProc(setProc)) return -2;

        BOOL changed = reinterpret_cast<SetInterval>(setProc)(enabled ? 1 : 0);
        // Verify even if the driver rejected the request, where possible.
        if (hsValidWglProc(getProc))
            return reinterpret_cast<GetInterval>(getProc)() != 0 ? 1 : 0;
        return changed ? (enabled ? 1 : 0) : -3;
    }
')
#end
class FrameSync {
    public static var active(default, null):Bool = false;
    public static var refreshRate(default, null):Int = 0;
    public static var pending(default, null):Bool = false;
    public static var error(default, null):String = "";

    #if (windows && cpp)
    static var installed:Bool = false;
    static var attempts:Int = 0;
    static var nextDisplayCheck:Float = 0;

    @:functionCode('return hsSetSwapInterval(enabled);')
    static function setSwapInterval(enabled:Bool):Int {
        return -2;
    }
    #end

    public static function install():Void {
        #if (windows && cpp)
        if (installed || Application.current == null || Application.current.window == null) return;
        var window = Application.current.window;
        installed = true;
        window.onRender.add(onRender);
        window.onRenderContextRestored.add(function(_:RenderContext) {
            active = false;
            request();
            Config.applyFrameRate();
        });
        // The first settings load may precede the first current GL context.
        request();
        #end
    }

    public static function request():Void {
        #if (windows && cpp)
        pending = true;
        attempts = 0;
        error = "";
        #else
        active = false;
        pending = false;
        error = Config.vsync ? "Runtime VSync is unavailable on this target." : "";
        #end
    }

    public static function description():String {
        if (pending) return "Applying VSync...";
        if (error != "") return error;
        if (active) {
            return refreshRate > 0
                ? "VSync ON - monitor: " + refreshRate + " Hz. Manual FPS cap paused."
                : "VSync ON - synchronized to the display.";
        }
        return "Synchronize frames to your monitor. Reduces screen tearing.";
    }

    #if (windows && cpp)
    static function readRefreshRate():Int {
        try {
            var window = Application.current.window;
            if (window == null) return 0;
            var mode = window.displayMode;
            // In windowed mode the actual monitor mode is authoritative.
            var display = window.display;
            if (!window.fullscreen && display != null && display.currentMode != null)
                mode = display.currentMode;
            if (mode != null && mode.refreshRate > 0) return Std.int(mode.refreshRate);
        } catch (_:Dynamic) {}
        return 0;
    }

    static function onRender(_:RenderContext):Void {
        if (pending) {
            var result = setSwapInterval(Config.vsync);
            // Context may be absent on the first frame; retry briefly.
            if (result == -1 && ++attempts < 8) return;

            pending = false;
            if (result >= 0) {
                active = result == 1;
                if (active != Config.vsync)
                    error = "Driver declined VSync " + (Config.vsync ? "ON" : "OFF") + ".";
            } else {
                // Preserve last confirmed state on a failed change.
                error = result == -1 ? "No current OpenGL context."
                    : result == -2 ? "Runtime VSync is unsupported by this renderer."
                    : "Graphics driver rejected VSync.";
            }

            refreshRate = active ? readRefreshRate() : 0;
            nextDisplayCheck = haxe.Timer.stamp() + 1;
            Config.applyFrameRate();

            if (error != "") {
                if (Config.vsync || active) Logger.warn("VSync: " + error + " Last confirmed active=" + active);
                else Logger.debug("VSync: " + error);
            } else {
                Logger.info("VSync " + (active ? "ON" : "OFF")
                    + " | display=" + refreshRate + " Hz"
                    + " | manual FPS cap=" + Config.fpsCap);
            }
        }

        // If the window is moved to another monitor, follow its refresh rate.
        if (active && haxe.Timer.stamp() >= nextDisplayCheck) {
            nextDisplayCheck = haxe.Timer.stamp() + 1;
            var hz = readRefreshRate();
            if (hz != refreshRate) {
                refreshRate = hz;
                Config.applyFrameRate();
            }
        }
    }
    #end
}
