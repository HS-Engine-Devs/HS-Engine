package system;

import system.Section.SwagSection;

/** One bar is numerator * (16 / denominator) sixteenth-note steps.
    BPM and existing song timestamps are always quarter-note based. */
typedef MeterData = {
    var numerator:Int;
    var denominator:Int;
}

class TimeSignature {
    public static var denominators(default, null):Array<Int> = [2, 4, 8, 16];

    public static function read(section:SwagSection):Null<MeterData> {
        if (section == null) return null;
        var raw:Dynamic = Reflect.field(section, "timeSignature");
        if (raw == null || !Reflect.isObject(raw)) return null;
        var n = Std.parseFloat(Std.string(Reflect.field(raw, "numerator")));
        var d = Std.parseFloat(Std.string(Reflect.field(raw, "denominator")));
        if (!Math.isFinite(n) || !Math.isFinite(d) || n != Math.floor(n) || d != Math.floor(d)
            || n < 1 || n > 32 || denominators.indexOf(Std.int(d)) == -1) return null;
        return {numerator: Std.int(n), denominator: Std.int(d)};
    }

    public static function of(section:SwagSection):MeterData {
        var meter = read(section);
        return meter == null ? {numerator: 4, denominator: 4} : meter;
    }

    public static inline function beatSteps(meter:MeterData):Int
        return Std.int(16 / meter.denominator);

    public static inline function barSteps(meter:MeterData):Int
        return meter.numerator * beatSteps(meter);

    public static inline function label(meter:MeterData):String
        return meter.numerator + "/" + meter.denominator;

    public static function sectionLength(section:SwagSection):Int {
        if (section == null) return 16;
        // A section can contain a partial bar or several bars.
        var raw = Std.parseFloat(Std.string(Reflect.field(section, "lengthInSteps")));
        if (Math.isFinite(raw) && raw >= 1 && raw == Math.floor(raw) && raw <= 2147483647)
            return Std.int(raw);
        return barSteps(of(section));
    }

    public static function hasMeter(sections:Array<SwagSection>):Bool {
        if (sections != null) for (section in sections) if (read(section) != null) return true;
        return false;
    }

    public static function variableSections(sections:Array<SwagSection>):Bool {
        if (sections != null) for (section in sections) if (sectionLength(section) != 16) return true;
        return false;
    }
}
