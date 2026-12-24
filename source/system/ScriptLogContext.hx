package system;

#if sys
import hscript.Interp;
import hscript.Parser;
import hscript.Expr;
import system.ModSupport.ModPaths;

/** A per-interpreter bridge, not the compiled static Logger class.
    It also attributes callbacks and nested imports to the actual script. */
private typedef OwnedScriptFunction = {
    var value:Dynamic;
    var path:String;
}

class ScriptLogContext {
    public var sink:String->Void;
    public var lastRunOK(default,null):Bool = true;
    public var lastCallOK(default,null):Bool = true;
    public var lastExpression(default,null):Expr;
    public var errorCount(default,null):Int = 0;

    var interp:Interp;
    var parser:Parser;
    var kind:String;
    var defaultPath:String;
    var activePath:String;
    var activeHook:String;
    var owners:Map<String,OwnedScriptFunction> = new Map();
    var lastReportedError:Dynamic;

    public function new(interp:Interp,parser:Parser,kind:String) {
        this.interp = interp;
        this.parser = parser;
        this.kind = kind;
        // An anonymous facade with variadic functions needs no implicit
        // haxe.PosInfos argument when called through HScript.
        interp.variables.set("Logger",{
            log: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs(null,args); }),
            debug: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("DEBUG",args); }),
            info: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("INFO",args); }),
            success: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("SUCCESS",args); }),
            warn: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("WARN",args); }),
            warning: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("WARN",args); }),
            error: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("ERROR",args); }),
            fatal: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("FATAL",args); }),
            trace: Reflect.makeVarArgs(function(args:Array<Dynamic>) { emitArgs("INFO",args); }),
            setLevel: function(level:String) { Logger.setLevel(level); },
            getLevel: function() { return Logger.minimumLevel; },
            flush: function() { Logger.flush(); }
        });
        interp.variables.set("trace",Reflect.makeVarArgs(function(args:Array<Dynamic>) {
            emitArgs("INFO",args);
        }));
    }

    function currentPath():String {
        if (activePath != null && activePath != "") return activePath;
        if (defaultPath != null && defaultPath != "") return defaultPath;
        return "<"+kind+">";
    }

    static function hasOrigin(path:String):Bool {
        return path != null && path != "" && path != "hscript";
    }

    function emit(level:String,value:Dynamic,?path:String, line:Int = 0, usePosition:Bool = true):Void {
        var source = hasOrigin(path) ? path : currentPath();
        if (usePosition) {
            // The hscript fork supplies origin/line when hscriptPos is
            // enabled. A callback can outlive an engine hook, so this is
            // preferable to simply using the last loaded script.
            try {
                var pos = interp.posInfos();
                if (pos != null && hasOrigin(pos.fileName) && pos.lineNumber > 0) {
                    source = pos.fileName;
                    line = pos.lineNumber;
                }
            } catch (_:Dynamic) {}
        }
        var hook = activeHook == null ? "callback" : activeHook;
        var emitted = Logger.write(level,value,"SCRIPT/"+kind+" "+source,hook,line);
        if (emitted != null && sink != null) {
            try { sink(emitted); } catch (_:Dynamic) {}
        }
    }

    function emitArgs(level:String,args:Array<Dynamic>):Void {
        var message = args.length == 0 ? "" : [for (v in args) Logger.stringify(v)].join(" ");
        emit(level == null ? Logger.inferLevel(message) : level,message);
    }

    public function reportError(error:Dynamic):Void {
        errorCount++;
        lastReportedError = error;
        var path = currentPath();
        var line = 0;
        var value = Logger.stringify(error);
        try {
            var origin:Dynamic = Reflect.field(error,"origin");
            var number:Dynamic = Reflect.field(error,"line");
            if (origin != null && hasOrigin(Std.string(origin))) path = Std.string(origin);
            if (number != null) {
                var parsed = Std.parseInt(Std.string(number));
                if (parsed != null && parsed > 0) line = parsed;
            }
        } catch (_:Dynamic) {}
        // Avoid adding the wrong/previous expression while reporting parser
        // errors. Preserve a native stack when available.
        var stack = haxe.CallStack.toString(haxe.CallStack.exceptionStack());
        if (stack != null && stack != "" && line == 0) value += "\n" + stack;
        emit("ERROR",value,path,line,false);
    }

    static function sameFunction(a:Dynamic,b:Dynamic):Bool {
        if (a == b) return true;
        if (a == null || b == null || !Reflect.isFunction(a) || !Reflect.isFunction(b)) return false;
        try { return Reflect.compareMethods(a,b); } catch (_:Dynamic) { return false; }
    }

    function rememberFunctions(before:Map<String,Dynamic>, path:String):Void {
        for (name in interp.variables.keys()) {
            var value = interp.variables.get(name);
            if (value == null || !Reflect.isFunction(value)) continue;
            var prior = before.get(name);
            if (prior != null && sameFunction(value,prior)) continue;
            var owner = owners.get(name);
            // Do not attribute a function from an inner import to its caller.
            if (owner != null && sameFunction(value,owner.value)) continue;
            owners.set(name,{value:value,path:path});
        }
    }

    /** Execute and restore attribution correctly even on parse/runtime errors. */
    function run(path:String,read:Void->String,primary:Bool):Dynamic {
        if (path == null || path == "") path = "<"+kind+">";
        var savedPath = activePath;
        var savedHook = activeHook;
        if (primary) defaultPath = path;
        activePath = path;
        activeHook = primary ? "load" : "import";
        var before:Map<String,Dynamic> = new Map();
        for (name in interp.variables.keys()) {
            var value = interp.variables.get(name);
            if (Reflect.isFunction(value)) before.set(name,value);
        }
        var previousErrors = errorCount;
        var parsed:Expr = null;
        var result:Dynamic = null;
        try {
            emit("DEBUG","Executing script",path,0,false);
            var source = read();
            if (source == null) throw "Missing script content";
            if (StringTools.startsWith(source,"\uFEFF")) source = source.substr("\uFEFF".length);
            parsed = parser.parseString(source,path);
            result = interp.execute(parsed);
        } catch (e:Dynamic) {
            if (errorCount == previousErrors || lastReportedError != e) reportError(e);
        }
        try { rememberFunctions(before,path); } catch (_:Dynamic) {}
        if (primary) lastExpression = parsed;
        lastRunOK = errorCount == previousErrors && parsed != null;
        if (lastRunOK) emit("DEBUG","Script loaded",path,0,false);
        activePath = savedPath;
        activeHook = savedHook;
        return result;
    }

    public function loadFile(path:String):Bool {
        run(path,function() {
            if (path == null || !ModPaths.exists(path)) throw "Script not found: " + path;
            return ModPaths.readContent(path);
        },true);
        return lastRunOK;
    }

    public function runSource(source:String,path:String):Bool {
        run(path,function() return source,true);
        return lastRunOK;
    }

    public function importScript(path:String):Dynamic {
        var resolved = ModPaths.script(path);
        if (resolved == null || !ModPaths.exists(resolved)) {
            reportError("Cannot import script: "+path);
            return null;
        }
        return run(resolved,function() return ModPaths.readContent(resolved),false);
    }

    public function call(name:String,args:Array<Dynamic>,?missingResult:Dynamic):Dynamic {
        lastCallOK = true;
        var func = interp.variables.get(name);
        if (func == null || !Reflect.isFunction(func)) return missingResult;
        var savedPath = activePath;
        var savedHook = activeHook;
        var owner = owners.get(name);
        activePath = owner != null && sameFunction(func,owner.value) ? owner.path : currentPath();
        activeHook = name;
        var previousErrors = errorCount;
        var result:Dynamic = null;
        try {
            result = Reflect.callMethod(null,func,args == null ? [] : args);
        } catch (e:Dynamic) {
            if (errorCount == previousErrors || lastReportedError != e) reportError(e);
        }
        lastCallOK = errorCount == previousErrors;
        activePath = savedPath;
        activeHook = savedHook;
        return result;
    }
}
#end
