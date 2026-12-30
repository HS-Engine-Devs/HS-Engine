package states;

import system.Conductor.BPMChangeEvent;
import flixel.FlxG;
import flixel.addons.transition.FlxTransitionableState;
import flixel.addons.ui.FlxUIState;
import flixel.math.FlxRect;
import flixel.util.FlxTimer;

using StringTools;

class MusicBeatState extends FlxUIState
{
	public static var curState:String;

	private var lastBeat:Float = 0;
	private var lastStep:Float = 0;

	private var curStep:Int = 0;
	private var curBeat:Int = 0;
	private var controls(get, never):Controls;

	#if sys
	public var scriptState:ModScripts = new ModScripts("state-hook");
	#end

	inline function get_controls():Controls
		return PlayerSettings.player1.controls;

	#if sys
	/** Refresh declarations without re-running UI creation hooks. */
	public function loadStateScripts(reset:Bool = false):Void {
		if (reset) { scriptState.disposePython(); scriptState = new ModScripts("state-hook"); }
        scriptState.pythonOwner = this;


		scriptState.interp.variables.set("add", function(value:flixel.FlxObject) {
			add(value);
		});

		scriptState.interp.variables.set("remove", function(value:flixel.FlxObject) {
			remove(value);
		});

		scriptState.interp.variables.set("controls", controls);

		scriptState.interp.variables.set("curBeat", curBeat);
		scriptState.interp.variables.set("curStep", curStep);

		scriptState.interp.variables.set("this", this);
		var stateName = CoolUtil.formatClass(this).split('states/')[1];
		for (mod in ModPaths.getModFolders()) {
			if (!mod.enabled || stateName == null) continue;
			var path = ModPaths.modPath(mod.folder, 'data/states/' + stateName + '.hx');
			if (!ModPaths.exists(path)) continue;
			try {
				scriptState.loadScript(path);
			} catch (error:Dynamic) {
				Logger.log("Error: loading state script " + path + ": " + error);
			}
		}
        if (stateName != null) {
            for (path in system.python.PythonPaths.hookPaths("states/"+stateName+".py"))
                scriptState.loadScript(path);
        }
		scriptState.interp.scriptObject = this;
	}
	#end

	override function create()
	{
		// thx again maru
		curState = CoolUtil.formatClass(this, false);

        #if sys
		if (!curState.endsWith("PlayState")) {
			loadStateScripts();
			scriptState.callFunction("create", [this]);
	    }
		#end

		if (transIn != null)
			Logger.debug("Transition region for " + curState + ": " + transIn.region);

		super.create();

		#if sys
		if (!curState.endsWith("PlayState")) {
		    scriptState.callFunction("createPost", [this]);
	    }
		#end
	}

	override function update(elapsed:Float)
	{
        #if sys
		if (!curState.endsWith("PlayState")) {
		    scriptState.callFunction("update", [elapsed, this]);
		}
		#end

		var oldStep:Int = curStep;

		updateCurStep();
		updateBeat();

        if (Conductor.tempoMap != null) {
            // At high BPM or after a dropped frame, more than one musical
            // step may have elapsed. Deliver each small crossing in order.
            var target = curStep;
            if (target > oldStep && target > 0) {
                var first = Std.int(Math.max(1, oldStep + 1));
                if (target - first > 256) first = target; // explicit/large clock jump
                for (step in first...(target + 1)) {
                    if (Conductor.tempoMap == null) break;
                    curStep = step;
                    updateBeat();
                    Conductor.syncTempo(Conductor.tempoMap.timeAt(step));
                    stepHit();
                }
                curStep = target;
                updateBeat();
                Conductor.syncTempo(Conductor.songPosition);
            }
        } else if (oldStep != curStep && curStep > 0)
            stepHit();

		super.update(elapsed);

        #if sys
		if (!curState.endsWith("PlayState")) {
		    scriptState.callFunction("updatePost", [elapsed, this]);
		}
		#end
	}

	private function updateBeat():Void
	{
		curBeat = Math.floor(curStep / 4);
	}

	private function updateCurStep():Void
	{
		if (Conductor.tempoMap != null) {
            Conductor.syncTempo(Conductor.songPosition);
            curStep = Math.floor(Conductor.tempoMap.stepAt(Conductor.songPosition) + 0.0000001);
            return;
        }
        var lastChange:BPMChangeEvent = {
			stepTime: 0,
			songTime: 0,
			bpm: 0
		}
		for (i in 0...Conductor.bpmChangeMap.length)
		{
			if (Conductor.songPosition >= Conductor.bpmChangeMap[i].songTime)
				lastChange = Conductor.bpmChangeMap[i];
		}

		curStep = lastChange.stepTime + Math.floor((Conductor.songPosition - lastChange.songTime) / Conductor.stepCrochet);
	}

    override public function destroy():Void {
        #if sys
        if (scriptState != null) scriptState.disposePython(true);
        #end
        super.destroy();
    }

	public function stepHit():Void
	{
		if (curStep % 4 == 0)
			beatHit();

        #if sys
		if (!curState.endsWith("PlayState")) {
		    scriptState.callFunction("stepHit", [curStep, this]);
		}
		#end
	}

	public function beatHit():Void
	{
        #if sys
		if (!curState.endsWith("PlayState")) {
		    scriptState.callFunction("beatHit", [curBeat, this]);
		}
		#end
	}
}
