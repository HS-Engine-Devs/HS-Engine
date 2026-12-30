package system.python;

#if (sys && desktop)
import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.Process;
import sys.thread.Deque;
import sys.thread.Lock;
import sys.thread.Thread;

/** Persistent local CPython process. One request per implemented callback;
    a reader thread blocks on the pipe rather than polling every game frame. */
class PythonRuntime {
    static var process:Process;
    static var responses:Deque<String>;
    static var ready:Lock;
    static var stdoutDone:Lock;
    static var stderrDone:Lock;
    static var unavailable:Bool = false;

    static function executable():String {
        var explicit = Sys.getEnv("HS_PYTHON_EXECUTABLE");
        if (explicit != null && FileSystem.exists(explicit) && !FileSystem.isDirectory(explicit))
            return FileSystem.fullPath(explicit);
        var name = #if windows "python.exe" #else "python3" #end;
        for (root in [Sys.getCwd(), Path.directory(Sys.programPath())]) {
            if (root == null || root == "") continue;
            var path = Path.join([root, "python", name]);
            if (FileSystem.exists(path) && !FileSystem.isDirectory(path)) return FileSystem.fullPath(path);
        }
        return null;
    }

    static function start():Bool {
        if (process != null) return true;
        if (unavailable) return false;
        try {
            var path = executable();
            if (path == null) throw "Missing Python runtime.";
            // -I prevents PYTHONPATH/user site injection; NOT a security sandbox.
            var child = new Process(path, ["-I", "-u", "-c", PythonBootstrap.source()]);
            var queue = new Deque<String>();
            var signal = new Lock();
            var outDone = new Lock();
            var errDone = new Lock();
            process = child;
            responses = queue;
            ready = signal;
            stdoutDone = outDone;
            stderrDone = errDone;
            Thread.create(function() {
                try {
                    while (true) {
                        var line = child.stdout.readLine();
                        queue.add(line);
                        signal.release();
                    }
                } catch (_:Dynamic) {
                    queue.add("");
                    signal.release();
                }
                outDone.release();
            });
            // Avoid a full stderr pipe blocking the worker.
            Thread.create(function() {
                try { while (true) child.stderr.readLine(); } catch (_:Dynamic) {}
                errDone.release();
            });
            // The macro-free bootstrap consumes exactly one Base64 line before JSON.
            child.stdin.writeString(PythonBootstrap.payload() + "\n");
            child.stdin.flush();
            var hello = exchange({op:"ping"}, 3.0);
            if (hello == null || hello.ok != true) throw "Python handshake failed";
            Logger.info("Python scripting ready (CPython " + hello.version + ")");
            return true;
        } catch (e:Dynamic) {
            fail(Std.string(e));
            return false;
        }
    }

    static function exchange(request:Dynamic, timeout:Float):Dynamic {
        process.stdin.writeString(Json.stringify(request) + "\n");
        process.stdin.flush();
        if (!ready.wait(timeout)) throw "Python callback timed out";
        var line = responses.pop(false);
        if (line == null || line == "") throw "Python worker exited";
        return Json.parse(line);
    }

    public static function request(data:Dynamic, timeout:Float = 0.25):Dynamic {
        if (!start()) return null;
        try {
            return exchange(data, timeout);
        } catch (e:Dynamic) {
            fail(Std.string(e));
            return null;
        }
    }

    static function fail(message:String):Void {
        unavailable = true;
        Logger.warn("[PYTHON] " + message + " | Python disabled for this session.");
        shutdown();
    }

    public static function shutdown():Void {
        var child = process;
        process = null;
        if (child != null) {
            try { child.kill(); } catch (_:Dynamic) {}
            // Let readers exit before freeing the native process handle.
            var outFinished = stdoutDone == null || stdoutDone.wait(0.1);
            var errFinished = stderrDone == null || stderrDone.wait(0.1);
            if (outFinished && errFinished) try { child.close(); } catch (_:Dynamic) {}
        }
    }
}
#else
class PythonRuntime {
    public static function request(data:Dynamic, timeout:Float = 0.25):Dynamic return null;
    public static function shutdown():Void {}
}
#end
