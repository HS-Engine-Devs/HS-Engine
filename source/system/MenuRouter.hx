package system;

import flixel.FlxG;
import states.MusicBeatState;
import states.TitleState;
import states.MainMenuState;

#if sys
import system.ModSupport.ModPaths;
import system.ModSupport.ModScriptState;
import system.python.PythonPaths;
using StringTools;
#end

/** One menu route: a mod hook owns the transition, otherwise use the stock menu. */
class MenuRouter
{
    public static function open(?source:MusicBeatState):Void
    {
        // Close before invoking ANY hook, even one that calls FlxG.switchState directly.
        StateTransition.run(function() resolve(source),
            function() FlxG.switchState(new MainMenuState()));
    }

    static function resolve(?source:MusicBeatState):Void
    {
        #if sys
        if (source != null && source.scriptState != null && source.scriptState.tryMenuHook()) {
            Logger.info("Menu route handled by state script");
            return;
        }

        // A state may not define its own hook. Use the CURRENT active TitleState
        // hook, including when a mod was just enabled/disabled in the library.
        if (!Std.isOfType(source, TitleState) && (ModPaths.script("data/states/TitleState") != null || PythonPaths.find("states/TitleState.py") != null)) {
            Logger.info("Routing through active mod TitleState hook");
            FlxG.switchState(new TitleState(true));
            return;
        }
        #end
        Logger.info("Opening standard main menu");
        FlxG.switchState(new MainMenuState());
    }

    #if sys
    /** Shared HScript switchState helper. A custom state wins over built-in names. */
    public static function switchScriptState(name:String):Bool
    {
        if (name == null) return false;
        name = name.trim();
        if (name.startsWith("data/states/")) name = name.substr("data/states/".length);
        if (name.endsWith(".hx")) name = name.substr(0, name.length - 3);
        if (name.length == 0) return false;
        try {
            var path = PythonPaths.custom("states/" + name);
            if (AssetCatalog.exists(path,openfl.utils.AssetType.TEXT)) {
                Logger.info("Opening custom state: " + name + " (" + path + ")");
                StateTransition.switchTo(new ModScriptState(path));
                return true;
            }
            switch (name) {
                case "MainMenuState": StateTransition.switchTo(new MainMenuState());
                case "TitleState": StateTransition.switchTo(new TitleState());
                case "OptionsState": StateTransition.switchTo(new states.OptionsState());
                case "ModState": StateTransition.switchTo(new states.ModState());
                case "FreeplayState": StateTransition.switchTo(new states.FreeplayState());
                case "StoryMenuState": StateTransition.switchTo(new states.StoryMenuState());
                default:
                    Logger.log("Warn: custom state not found: " + name);
                    return false;
            }
            return true;
        } catch (error:Dynamic) {
            Logger.log("Error: could not open state " + name + ": " + error);
            return false;
        }
    }
    #end
}
