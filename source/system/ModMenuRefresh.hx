package system;

/** Pure decision logic, independent of Flixel and the filesystem. */
class ModMenuRefresh
{
    public static function changed(before:Array<String>, after:Array<String>):Bool
    {
        if (before.length != after.length) return true;
        for (name in before) if (!after.contains(name)) return true;
        return false;
    }

    public static function requiresRestart(before:Array<String>, after:Array<String>,
        beforeMarked:Array<String>, afterMarked:Array<String>, refreshed:Bool = false):Bool
    {
        for (name in before)
            if (!after.contains(name) && beforeMarked.contains(name)) return true;
        for (name in after)
            if (!before.contains(name) && afterMarked.contains(name)) return true;

        // Explicit Refresh also reloads already-active restart-dependent mods.
        if (refreshed)
            for (name in after) if (afterMarked.contains(name)) return true;
        return false;
    }
}
