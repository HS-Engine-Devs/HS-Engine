package system;

import Logger.LogEntry;

typedef ConsoleSpan = {
    var text:String;
    var color:Int;
}

typedef ConsoleRow = {
    var id:Int;
    var part:Int;
    var spans:Array<ConsoleSpan>;
}

/** Pure layout/filter model. Only visible rows are rendered by OpenFL. */
class ConsoleLogView {
    public static inline var TEXT:Int = 0xDCE5F0;
    public static inline var TIME:Int = 0x69D7DE;
    public static inline var SCRIPT_CATEGORY:Int = 0xF5A766;
    public static inline var PYTHON_CATEGORY:Int = 0x5FAFFF;
    public static inline var SOURCE:Int = 0xD99CF2;
    public static inline var HOOK:Int = 0x83B4FF;
    public static inline var LINE:Int = 0x8B99AD;
    public static inline var MAX_ROWS:Int = 2400;

    public static function levelColor(level:String):Int {
        return switch (level) {
            case "DEBUG": 0x9CAAC0;
            case "SUCCESS": 0xB6F28E;
            case "WARN": 0xFFCE76;
            case "ERROR" | "FATAL": 0xFF7F88;
            default: 0x79C897;
        }
    }

    public static function matches(entry:LogEntry, filter:String, clearedThrough:Int):Bool {
        if (entry.id <= clearedThrough) return false;
        if (filter == "PYTHON") return Logger.sourceParts(entry.source).category == "PYTHON";
        return filter == "ALL" || entry.level == filter;
    }

    public static function filtered(entries:Array<LogEntry>, filter:String, clearedThrough:Int):Array<LogEntry> {
        return [for (entry in entries) if (matches(entry,filter,clearedThrough)) entry];
    }

    static function wrapEntry(entry:LogEntry, columns:Int):Array<ConsoleRow> {
        var parts = Logger.sourceParts(entry.source);
        var pieces:Array<ConsoleSpan> = [
            {text:entry.timestamp, color:TIME},
            {text:" ", color:TEXT},
            {text:"["+entry.level+"]", color:levelColor(entry.level)},
            {text:" ", color:TEXT}
        ];
        if (parts.category != "") {
            pieces.push({text:"["+parts.category+"]",color:parts.category == "PYTHON" ? PYTHON_CATEGORY : SCRIPT_CATEGORY});
            pieces.push({text:" ",color:TEXT});
        }
        pieces.push({text:"[",color:TEXT});
        pieces.push({text:parts.location,color:SOURCE});
        if (entry.hook != "") {
            pieces.push({text:"::", color:TEXT});
            pieces.push({text:entry.hook, color:HOOK});
        }
        if (entry.line > 0) {
            pieces.push({text:":", color:TEXT});
            pieces.push({text:Std.string(entry.line), color:LINE});
        }
        pieces.push({text:"] ", color:TEXT});
        pieces.push({text:entry.text, color:TEXT});
        var rows:Array<ConsoleRow> = [];
        var spans:Array<ConsoleSpan> = [];
        var used = 0;
        function finish():Void {
            rows.push({id:entry.id, part:rows.length, spans:spans});
            spans = [];
            used = 0;
        }
        for (piece in pieces) {
            var lines = piece.text.split("\n");
            for (i in 0...lines.length) {
                if (i > 0) finish();
                // Tabs would make fixed-column wrapping inaccurate.
                var line = StringTools.replace(lines[i],"\t","    ");
                var offset = 0;
                while (offset < line.length) {
                    if (used == columns) finish();
                    var n = Std.int(Math.min(columns-used,line.length-offset));
                    spans.push({text:line.substr(offset,n),color:piece.color});
                    used += n;
                    offset += n;
                }
            }
        }
        if (spans.length > 0 || rows.length == 0) finish();
        return rows;
    }

    /** Keep bounded display history even if a script emits massive exceptions. */
    public static function rows(entries:Array<LogEntry>, columns:Int):Array<ConsoleRow> {
        columns = Std.int(Math.max(12,columns));
        var result:Array<ConsoleRow> = [];
        var i = entries.length;
        while (i > 0 && result.length < MAX_ROWS) {
            var group = wrapEntry(entries[--i],columns);
            var j = group.length;
            while (j > 0 && result.length < MAX_ROWS) result.push(group[--j]);
        }
        result.reverse();
        return result;
    }
}
