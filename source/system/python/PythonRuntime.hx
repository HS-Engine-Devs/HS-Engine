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

    /** Resolve absolute executable paths. Never look for Python inside a mod,
        or rely on Windows' implicit current-directory executable lookup. */
    static function executables():Array<String> {
        var result:Array<String> = [];
        var seen:Map<String, Bool> = new Map();
        var name = #if windows "python.exe" #else "python3" #end;
        function add(path:String):Void {
            if (path == null || path == "") return;
            try {
                if (!FileSystem.exists(path) || FileSystem.isDirectory(path)) return;
                var full = FileSystem.fullPath(path);
                var key = #if windows full.toLowerCase() #else full #end;
                if (seen.exists(key)) return;
                seen.set(key, true);
                result.push(full);
            } catch (_:Dynamic) {}
        }

        // Explicit developer override, then the portable runtime next to the EXE.
        var explicit = Sys.getEnv("HS_PYTHON_EXECUTABLE");
        if (explicit != null && explicit != "") {
            add(explicit);
            if (result.length == 0)
                Logger.python("WARN","HS_PYTHON_EXECUTABLE does not point to a file: " + explicit);
        }
        for (root in [Path.directory(Sys.programPath()), Sys.getCwd()]) {
            if (root == null || root == "") continue;
            add(Path.join([root, "python", name]));
        }

        // An installed interpreter can be used without opening PowerShell first.
        var envPath = Sys.getEnv("PATH");
        if (envPath != null) {
            for (entry in envPath.split(#if windows ";" #else ":" #end)) {
                var dir = StringTools.trim(entry);
                if (dir.length >= 2 && dir.charAt(0) == '"' && dir.charAt(dir.length - 1) == '"')
                    dir = dir.substr(1, dir.length - 2);
                if (dir == "" || !Path.isAbsolute(dir)) continue;
                #if windows
                // Microsoft Store aliases may launch an installer rather than CPython.
                var normalized = StringTools.replace(dir.toLowerCase(), "\\", "/");
                while (StringTools.endsWith(normalized, "/")) normalized = normalized.substr(0, normalized.length - 1);
                if (StringTools.endsWith(normalized, "/microsoft/windowsapps")) continue;
                #end
                add(Path.join([dir, name]));
            }
        }

        #if windows
        // python.org installers often do not add themselves to PATH.
        var installations:Array<{path:String, version:Int}> = [];
        var roots:Array<String> = [];
        var local = Sys.getEnv("LOCALAPPDATA");
        if (local != null && local != "") roots.push(Path.join([local, "Programs", "Python"]));
        for (variable in ["ProgramFiles", "ProgramW6432", "ProgramFiles(x86)"]) {
            var root = Sys.getEnv(variable);
            if (root != null && root != "") roots.push(root);
        }
        var pattern = ~/^Python3([0-9]+)(-[0-9]+)?$/i;
        for (root in roots) {
            try {
                if (!FileSystem.exists(root) || !FileSystem.isDirectory(root)) continue;
                for (entry in FileSystem.readDirectory(root)) {
                    if (!pattern.match(entry)) continue;
                    var version = Std.parseInt(pattern.matched(1));
                    if (version != null)
                        installations.push({path:Path.join([root, entry, name]), version:version});
                }
            } catch (_:Dynamic) {}
        }
        installations.sort(function(a, b) return b.version - a.version);
        for (installation in installations) add(installation.path);
        #end
        return result;
    }

    static function start():Bool {
        if (process != null) return true;
        if (unavailable) return false;
        var candidates = executables();
        if (candidates.length == 0) {
            fail("Missing Python runtime. Put the complete CPython embeddable package in python/ next to the game EXE, install Python on PATH or set HS_PYTHON_EXECUTABLE.");
            return false;
        }
        for (path in candidates) {
            try {
                startProcess(path);
                return true;
            } catch (e:Dynamic) {
                Logger.python("WARN","Cannot start " + path + ": " + Std.string(e));
                shutdown();
            }
        }
        fail("No usable Python interpreter found. See README_PYTHON_RUNTIME_PL.md.");
        return false;
    }

    static function startProcess(path:String):Void {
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
        Logger.python("INFO","Python scripting ready (CPython " + hello.version + ") | executable=" + path);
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
        Logger.python("WARN",message + " | Python disabled for this session.");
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
