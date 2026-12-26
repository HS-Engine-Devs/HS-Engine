package system;

using StringTools;

/** Pure parsing and selection helpers, independent of Flixel and asset IO. */
class FreeplayCatalog
{
    public static function difficulties(values:Array<String>):Array<String>
    {
        if (values == null) return ["easy", "normal", "hard"];
        var result:Array<String> = [];
        for (value in values) {
            if (value == null) continue;
            var clean = value.trim().toLowerCase();
            if (clean != "" && clean.indexOf("/") < 0 && clean.indexOf("\\") < 0
                && clean.indexOf(":") < 0 && result.indexOf(clean) < 0)
                result.push(clean);
        }
        return result.length == 0 ? ["easy", "normal", "hard"] : result;
    }

    public static function displayName(name:String):String
        return name.replace("_", " ").replace("-", " ");

    public static function wrap(index:Int, count:Int):Int
        return count <= 0 ? 0 : ((index % count) + count) % count;

    public static function difficultyIndex(values:Array<String>, preferred:String):Int
    {
        if (values.length == 0) return 0;
        var index = values.indexOf(preferred == null ? "normal" : preferred.toLowerCase());
        if (index < 0) index = values.indexOf("normal");
        return index < 0 ? 0 : index;
    }

    public static function parseLine(line:String, source:String):Null<FreeplayEntry>
    {
        if (line == null) return null;
        line = line.trim();
        if (line == "" || line.startsWith("#") || line.startsWith("//")) return null;
        var parts = line.split(":");
        var name = parts[0].trim();
        if (name == "" || name == "." || name == ".." || name.indexOf("/") >= 0 || name.indexOf("\\") >= 0)
            return null;
        var week:Null<Int> = parts.length > 2 ? Std.parseInt(parts[2].trim()) : null;
        return {
            name: name,
            character: parts.length > 1 && parts[1].trim() != "" ? parts[1].trim() : "face",
            week: week == null ? 0 : Std.int(Math.max(0, week)),
            difficulties: difficulties(parts.length > 3 ? parts[3].split(",") : null),
            source: source
        };
    }
}

typedef FreeplayEntry = {
    var name:String;
    var character:String;
    var week:Int;
    var difficulties:Array<String>;
    var source:String;
}
