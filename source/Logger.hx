package;

import haxe.PosInfos;
import haxe.Timer;

#if sys
import sys.io.File;
import sys.FileSystem;
#end
#if (cpp || hl || neko || java || cs || eval || python)
import sys.thread.Mutex;
#end

using StringTools;

/** Structured, uncolored records shared with the in-game console. */
typedef LogEntry = {
    var id:Int;
    var timestamp:String;
    var level:String;
    var source:String;
    var hook:String;
    var line:Int;
    var text:String;
    var plain:String;
}

private typedef RepeatedLog = {
    var level:String;
    var source:String;
    var hook:String;
    var line:Int;
    var text:String;
    var until:Float;
    var repeats:Int;
}

/** Thread-safe engine logger. Script callers use write() with their own context. */
class Logger {
    public static var dateColorCode:String = "\x1b[36m";
    public static var classColorCode:String = "\x1b[35m";
    public static var scriptCategoryColorCode:String = "\x1b[38;5;208m";
    public static var pythonCategoryColorCode:String = "\x1b[38;5;75m";
    public static var methodColorCode:String = "\x1b[34m";
    public static var lineNumberColorCode:String = "\x1b[90m";
    public static var levelColorCode:String = "\x1b[32m";
    public static var logFilePath:String;
    public static var latestFilePath(default,null):String = "logs/latest.log";
    public static var errorFilePath(default,null):String = "logs/errors.log";

    public static var consoleEnabled:Bool = true;
    public static var colorsEnabled:Bool = true;
    public static var minimumLevel(default,null):String = "DEBUG";

    static inline var FLUSH_INTERVAL:Float = 0.25;
    static inline var REPEAT_INTERVAL:Float = 1.0;
    static inline var MAX_PENDING:Int = 128;
    static inline var MAX_REPEAT_KEYS:Int = 256;
    static inline var MAX_TEXT:Int = 16384;
    static var initialized = false;
    static var fileEnabled = false;
    static var closed = false;
    static var lastFlush:Float = 0;
    static var pending:Array<String> = [];
    static var pendingErrors:Array<String> = [];
    static var repeatEntries:Map<String,RepeatedLog> = new Map();
    static var repeatKeys = 0;
    public static inline var HISTORY_LIMIT:Int = 400;
    static var recent:Array<LogEntry> = [];
    static var nextEntryId:Int = 0;
    #if (cpp || hl || neko || java || cs || eval || python)
    static var mutex = new Mutex();
    #end

    static inline function lock():Void {
        #if (cpp || hl || neko || java || cs || eval || python)
        mutex.acquire();
        #end
    }
    static inline function unlock():Void {
        #if (cpp || hl || neko || java || cs || eval || python)
        mutex.release();
        #end
    }

    /** Safe for nulls, numbers, arrays, arbitrary objects and exceptions. */
    public static function stringify(value:Dynamic):String {
        var result:String;
        try { result = value == null ? "null" : Std.string(value); }
        catch (_:Dynamic) { result = "<unprintable value>"; }
        if (result == null) result = "null";
        if (result.length > MAX_TEXT) result = result.substr(0,MAX_TEXT) + " ... [truncated]";
        return result;
    }

    static function clean(text:String, multiline:Bool):String {
        if (text == null) return "";
        text = text.replace("\r\n","\n").replace("\r","\n").replace("\x1b","").replace("\x00","");
        return text.replace("\n",multiline ? "\n    | " : " ");
    }

    static function normalize(level:String):String {
        if (level == null) return "INFO";
        return switch (level.toUpperCase().trim()) {
            case "TRACE" | "DEBUG": "DEBUG";
            case "WARN" | "WARNING": "WARN";
            case "ERR" | "ERROR": "ERROR";
            case "FATAL": "FATAL";
            case "OK" | "SUCCESS": "SUCCESS";
            default: "INFO";
        }
    }

    static function rank(level:String):Int {
        return switch (level) {
            case "DEBUG": 0;
            case "WARN": 2;
            case "ERROR": 3;
            case "FATAL": 4;
            default: 1;
        }
    }

    public static function setLevel(level:String):Void {
        lock();
        minimumLevel = normalize(level);
        unlock();
    }

    public static function inferLevel(value:Dynamic):String {
        var s = stringify(value).toLowerCase().trim();
        if (s.startsWith("fatal:") || s.startsWith("[fatal]")) return "FATAL";
        if (s.startsWith("error") || s.startsWith("[error]") || s.startsWith("exception:")) return "ERROR";
        if (s.startsWith("warn") || s.startsWith("[warn]")) return "WARN";
        if (s.startsWith("debug:") || s.startsWith("[debug]")) return "DEBUG";
        return "INFO";
    }

    public static function init():Void {
        lock();
        initializeUnlocked();
        unlock();
    }

    static function initializeUnlocked():Void {
        if (initialized) return;
        initialized = true;
        lastFlush = Timer.stamp();
        #if sys
        try {
            if (!FileSystem.exists("logs")) FileSystem.createDirectory("logs");
            var stamp = DateTools.format(Date.now(),"%Y-%m-%d_%H-%M-%S");
            var base = "logs/session-" + stamp;
            var suffix = 0;
            var path = base + ".txt";
            while (FileSystem.exists(path)) { suffix++; path = base + "-" + suffix + ".txt"; }
            logFilePath = path;
            var header = "=== HS Engine logging session " + Date.now().toString() + " ===\n";
            File.saveContent(path,header);
            File.saveContent(latestFilePath,header);
            File.saveContent(errorFilePath,header);
            fileEnabled = true;
        } catch (e:Dynamic) {
            fileEnabled = false;
            rawConsole("[LOGGER WARN] Cannot initialize log files: " + stringify(e));
        }
        #end
    }

    static function rawConsole(line:String):Void {
        if (!consoleEnabled) return;
        try {
            #if sys
            Sys.println(line);
            #else
            haxe.Log.trace(line,null);
            #end
        } catch (_:Dynamic) {}
    }

    static function color(level:String):String {
        return switch (level) {
            case "DEBUG": "\x1b[90m";
            case "SUCCESS": "\x1b[92m";
            case "WARN": "\x1b[33m";
            case "ERROR" | "FATAL": "\x1b[31m";
            default: "\x1b[32m";
        }
    }

    static function fromPos(level:String, message:Dynamic, pos:PosInfos, category:String = ""):String {
        var source = "ENGINE";
        var method = "";
        var line = 0;
        if (pos != null) {
            if (pos.className != null && pos.className != "") source = pos.className;
            else if (pos.fileName != null && pos.fileName != "") source = pos.fileName;
            if (pos.methodName != null) method = pos.methodName;
            if (pos.lineNumber > 0) line = pos.lineNumber;
        }
        if (category != "") source = category + " " + source;
        return write(level,message,source,method,line);
    }

    // Existing compiled call sites continue to receive automatic Haxe PosInfos.
    public static function log(message:Dynamic,?pos:PosInfos):Void {
        var text = stringify(message);
        fromPos(inferLevel(text),text,pos);
    }
    public static function debug(message:Dynamic,?pos:PosInfos):Void { fromPos("DEBUG",message,pos); }
    public static function info(message:Dynamic,?pos:PosInfos):Void { fromPos("INFO",message,pos); }
    public static function success(message:Dynamic,?pos:PosInfos):Void { fromPos("SUCCESS",message,pos); }
    public static function warn(message:Dynamic,?pos:PosInfos):Void { fromPos("WARN",message,pos); }
    public static function warning(message:Dynamic,?pos:PosInfos):Void { fromPos("WARN",message,pos); }
    public static function error(message:Dynamic,?pos:PosInfos):Void { fromPos("ERROR",message,pos); }
    public static function fatal(message:Dynamic,?pos:PosInfos):Void { fromPos("FATAL",message,pos); }

    /** Native Python runtime messages retain Haxe caller info, with a separate category. */
    public static function python(level:String,message:Dynamic,?pos:PosInfos):Void {
        fromPos(level,message,pos,"PYTHON");
    }

    /** Returns the uncolored emitted line, or null if filtered/coalesced. */
    public static function write(level:String,value:Dynamic,source:String,hook:String = "",line:Int = 0):String {
        // Format arbitrary user objects before taking the mutex: their
        // toString() may itself call Logger.
        var text = clean(stringify(value),true);
        level = normalize(level);
        source = source == null || source == "" ? "ENGINE" : clean(source,false);
        hook = clean(hook,false);
        var emitted:String = null;
        lock();
        try {
            initializeUnlocked();
            if (!closed && rank(level) >= rank(minimumLevel)) {
                var now = Timer.stamp();
                var key = level+"\x1f"+source+"\x1f"+hook+"\x1f"+line+"\x1f"+text;
                var entry = repeatEntries.get(key);
                if (entry != null && now < entry.until) {
                    entry.repeats++;
                } else {
                    if (entry != null) {
                        summarizeUnlocked(entry);
                        repeatEntries.remove(key);
                        repeatKeys--;
                    }
                    if (repeatKeys < MAX_REPEAT_KEYS) {
                        repeatEntries.set(key,{level:level,source:source,hook:hook,line:line,text:text,
                            until:now+REPEAT_INTERVAL,repeats:0});
                        repeatKeys++;
                    }
                    emitted = emitUnlocked(level,source,hook,line,text);
                }
                if (now-lastFlush >= FLUSH_INTERVAL || pending.length >= MAX_PENDING
                    || (emitted != null && rank(level) >= rank("ERROR"))) {
                    expireUnlocked(now,false);
                    flushUnlocked(now);
                }
            }
        } catch (e:Dynamic) {
            rawConsole("[LOGGER WARN] Logging failed: " + stringify(e));
        }
        unlock();
        return emitted;
    }

    /** Decode script/runtime categories without changing write() or LogEntry.
        Split only the first space: mod directories and filenames may contain spaces. */
    public static function sourceParts(source:String):{category:String,location:String} {
        if (source == "PYTHON" || (source != null && source.startsWith("PYTHON "))) {
            var path = source.length > 7 ? source.substr(7) : "";
            return {category:"PYTHON",location:path == "" ? "<python>" : path};
        }
        if (source != null && source.startsWith("SCRIPT/")) {
            var separator = source.indexOf(" ");
            if (separator > 7) {
                var path = source.substr(separator+1);
                return {category:source.substr(0,separator),location:path == "" ? "<script>" : path};
            }
            if (separator == -1 && source.length > 7) return {category:source,location:"<script>"};
        }
        return {category:"",location:source == null ? "ENGINE" : source};
    }

    static function emitUnlocked(level:String,source:String,hook:String,line:Int,text:String):String {
        var date = Date.now();
        var millis = Std.int(date.getTime() % 1000);
        var timestamp = date.toString()+"."+StringTools.lpad(Std.string(millis),"0",3);
        var parts = sourceParts(source);
        var location = parts.location + (hook == "" ? "" : "::"+hook) + (line > 0 ? ":"+line : "");
        var plain = timestamp + " ["+level+"] " + (parts.category == "" ? "" : "["+parts.category+"] ")
            + "["+location+"] "+text;
        var record:LogEntry = {id:++nextEntryId, timestamp:timestamp, level:level,
            source:source, hook:hook, line:line, text:text, plain:plain};
        levelColorCode = color(level);
        rawConsole(formatConsoleEntry(record));
        recent.push(record);
        if (recent.length > HISTORY_LIMIT) recent.shift();
        if (fileEnabled) {
            pending.push(plain);
            if (rank(level) >= rank("ERROR")) pendingErrors.push(plain);
        }
        return plain;
    }

    /** Each location component has its original independent ANSI color. */
    public static function formatConsoleEntry(entry:LogEntry):String {
        if (!colorsEnabled) return entry.plain;
        var reset = "\x1b[0m";
        var parts = sourceParts(entry.source);
        return dateColorCode + entry.timestamp + reset + " "
            + color(entry.level) + "[" + entry.level + "]" + reset + " "
            + (parts.category == "" ? "" : (parts.category == "PYTHON" ? pythonCategoryColorCode : scriptCategoryColorCode) + "[" + parts.category + "]" + reset + " ")
            + "[" + classColorCode + parts.location + reset
            + (entry.hook == "" ? "" : "::" + methodColorCode + entry.hook + reset)
            + (entry.line <= 0 ? "" : ":" + lineNumberColorCode + entry.line + reset)
            + "] " + entry.text;
    }

    static function summarizeUnlocked(entry:RepeatedLog):Void {
        if (entry.repeats > 0)
            emitUnlocked(entry.level,entry.source,entry.hook,entry.line,
                "[repeated "+entry.repeats+" more times] "+entry.text);
    }

    static function expireUnlocked(now:Float,all:Bool):Void {
        var expired:Array<String> = [];
        for (key in repeatEntries.keys()) {
            var entry = repeatEntries.get(key);
            if (all || now >= entry.until) {
                summarizeUnlocked(entry);
                expired.push(key);
            }
        }
        for (key in expired) { repeatEntries.remove(key); repeatKeys--; }
    }

    #if sys
    static function append(path:String,lines:Array<String>):Void {
        if (lines.length == 0) return;
        var file = File.append(path,false);
        try {
            file.writeString(lines.join("\n")+"\n");
        } catch (e:Dynamic) {
            try { file.close(); } catch (_:Dynamic) {}
            throw e;
        }
        file.close();
    }
    #end

    static function flushUnlocked(now:Float):Void {
        lastFlush = now;
        #if sys
        if (fileEnabled && pending.length > 0) {
            try {
                append(logFilePath,pending);
                append(latestFilePath,pending);
                append(errorFilePath,pendingErrors);
            } catch (e:Dynamic) {
                // Never recursively call Logger from an I/O failure.
                fileEnabled = false;
                rawConsole("[LOGGER WARN] Disk logging disabled: " + stringify(e));
            }
        }
        #end
        pending = [];
        pendingErrors = [];
    }

    /** Called once per frame by Main; ordinary logs are written in batches. */
    public static function update():Void {
        var now = Timer.stamp();
        if (now-lastFlush < FLUSH_INTERVAL) return;
        lock();
        try {
            if (initialized && !closed) { expireUnlocked(now,false); flushUnlocked(now); }
        } catch (_:Dynamic) {}
        unlock();
    }

    public static function flush():Void {
        lock();
        try {
            if (initialized) { expireUnlocked(Timer.stamp(),true); flushUnlocked(Timer.stamp()); }
        } catch (_:Dynamic) {}
        unlock();
    }

    public static function close():Void {
        lock();
        try {
            if (initialized && !closed) {
                expireUnlocked(Timer.stamp(),true);
                flushUnlocked(Timer.stamp());
                closed = true;
            }
        } catch (_:Dynamic) {}
        unlock();
    }

    /** A detached snapshot: UI code never accesses Logger's mutable history. */
    public static function recentEntries():Array<LogEntry> {
        lock();
        var copy = [for (e in recent) {id:e.id, timestamp:e.timestamp, level:e.level,
            source:e.source, hook:e.hook, line:e.line, text:e.text, plain:e.plain}];
        unlock();
        return copy;
    }

    public static function latestEntryId():Int {
        lock();
        var id = nextEntryId;
        unlock();
        return id;
    }

    public static function recentLines():Array<String> {
        lock();
        var copy = [for (entry in recent) entry.plain];
        unlock();
        return copy;
    }
}
