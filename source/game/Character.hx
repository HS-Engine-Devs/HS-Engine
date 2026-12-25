package game;

import haxe.Json;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxSort;
import openfl.utils.Assets;
import flixel.animation.FlxBaseAnimation;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.FlxGraphic;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import openfl.display.BitmapData;

using StringTools;

class Character extends FlxSprite
{
	public var stunned:Bool = false;

	public var animationNotes:Array<Dynamic> = [];
	public var animationsArray:Array<AnimStuff> = [];
	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;

	public var isPlayer:Bool = false;
	public var curCharacter:String = 'bf';

	public var holdTimer:Float = 0;
	public var singDuration:Float = 4;

	public var danceIdle:Bool = false;
	public var healthIcon:String = 'face';

	public var cameraOffset:Array<Float> = [0,0];
	public var characterOffset:Array<Float> = [0,0];

	public var imageFile:String = '';
    public var adobeAtlas(default, null):CharacterAdobeAtlas;
    public var atlasType(default, null):String;
    public var atlasSize:Array<Float>;
    public var atlasLoadError(default, null):String;
	public var jsonScale:Float = 1;
	public var goofyAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	public var skipDance:Bool = false;

	public var knifeRaised:Bool = false;
	public var finishedLowering:Bool = false;	
	public var danceLockout:Bool = false;
    public var canAutoAnim(get, never):Bool;
    var actionAnimation:String;
    var actionBounded:Bool = false;
    var actionInTail:Bool = false;
    var actionHoldRemaining:Float = 0;
    var actionRetainFinal:Bool = false;

    function get_canAutoAnim():Bool {
        if (danceLockout) return false;
        var current = animation.curAnim;
        if (actionAnimation == null || current == null || current.name != actionAnimation) return true;
        if (actionBounded) return false;
        return current.finished && !current.looped && animation.getByName(current.name + "-loop") == null;
    }

    /** Explicit actions can interrupt other actions, but idle/ordinary sing
        waits until they finish. Looping actions require an explicit release. */
    public function playAction(name:String, force:Bool = true):Bool {
        if (name == null || animation.getByName(name) == null) return false;
        playAnim(name, force);
        actionAnimation = name;
        holdTimer = 0;
        return true;
    }

    /** A combat-style one-shot may have a separate -hold or -loop pose.
        Play the introductory animation fully; bound looping/tail poses so
        a character can always return to automatic animation. */
    public function playBoundedAction(name:String, holdSeconds:Float = 0.3, retainFinal:Bool = false):Bool {
        if (!playAction(name)) return false;
        actionBounded = true;
        actionInTail = false;
        actionHoldRemaining = Math.isFinite(holdSeconds) ? Math.max(0, holdSeconds) : 0.3;
        actionRetainFinal = retainFinal;
        return true;
    }

    public function releaseAction():Void {
        actionAnimation = null;
        actionBounded = false;
        actionInTail = false;
        actionHoldRemaining = 0;
        actionRetainFinal = false;
    }

    public function isHoldingFinalPose():Bool {
        return actionBounded && actionRetainFinal && animation.curAnim != null
            && animation.curAnim.name == actionAnimation;
    }

    /** Ending a temporary action is not a beat-driven dance. A chart may
        disable bops (skipDance) while still allowing explicit recovery. */
    function finishBoundedAction():Void {
        releaseAction();
        if (debugMode || stunned || danceLockout) return;
        if (animation.getByName("idle") != null) {
            playAnim("idle", true);
        } else if (animation.getByName("danceLeft") != null) {
            playAnim("danceLeft", true);
        }
        holdTimer = 0;
    }

    function advanceBoundedAction(elapsed:Float):Bool {
        if (!actionBounded) return false;
        var current = animation.curAnim;
        if (current == null || current.name != actionAnimation) {
            releaseAction();
            return false;
        }
        // A looped intro or any tail has a finite hold budget. A non-looped
        // tail may finish sooner; honor the character's existing loop flag.
        if (current.looped || actionInTail) {
            // A finale is allowed to keep its authored loop or last frame.
            if (actionRetainFinal) return true;
            actionHoldRemaining -= Math.max(0, elapsed);
            if (actionHoldRemaining <= 0 || (!current.looped && current.finished))
                finishBoundedAction();
            return true;
        }
        if (!current.finished) return true;
        var next = current.name + "-hold";
        if (animation.getByName(next) == null) next = current.name + "-loop";
        if ((!actionRetainFinal && actionHoldRemaining <= 0) || animation.getByName(next) == null) {
            if (!actionRetainFinal) finishBoundedAction();
            return true;
        }
        var budget = actionHoldRemaining;
        var retainFinal = actionRetainFinal;
        playAnim(next, true);
        actionAnimation = next;
        actionBounded = true;
        actionInTail = true;
        actionHoldRemaining = budget;
        actionRetainFinal = retainFinal;
        return true;
    }
	public var blinkTime:Float = 0;

	public var BLINK_MIN:Float = 1;
	public var BLINK_MAX:Float = 3;

	public function new(x:Float, y:Float, ?character:String = "bf", ?isPlayer:Bool = false, ?editorPreview:Bool = false)
	{
		super(x, y);

		#if (haxe >= "4.0.0")
		animOffsets = new Map();
		#else
		animOffsets = new Map<String, Array<Dynamic>>();
		#end

		curCharacter = character;
		this.isPlayer = isPlayer;
		debugMode = editorPreview;

		loadCharacterJson(curCharacter);
		recalculateDanceIdle();
		dance();

		if (isPlayer)
		{
			flipX = !flipX;

			// Doesn't flip for BF, since his are already in the right place???
			if (!curCharacter.startsWith('bf'))
			{
				// var animArray
                swapAnimationFrames('singRIGHT', 'singLEFT');

				// IF THEY HAVE MISS ANIMATIONS??
                swapAnimationFrames('singRIGHTmiss', 'singLEFTmiss');
			}
		}

		// The editor must not read gameplay-only song data.
		if (!editorPreview) switch(curCharacter)
		{
			case 'pico-speaker':
				skipDance = true;
				loadMappedAnims();
				playAnim("shoot1");
		}
	}

    function swapAnimationFrames(a:String, b:String):Void {
        var first = animation.getByName(a);
        var second = animation.getByName(b);
        if (first == null || second == null) return;
        var old = first.frames;
        first.frames = second.frames;
        second.frames = old;
    }

    public function loadCharacterJson(character:String) {
		var path=system.AssetCatalog.dataPath("characters/"+character+".json",true);
        if (path==null) path=system.AssetCatalog.dataPath("characters/"+character+".txt",true);
        if (path==null) path=system.AssetCatalog.dataPath("characters/bf.json",true);
        if (path==null) path=system.AssetCatalog.dataPath("characters/bf.txt",true);
        var rawJson:String=system.AssetCatalog.readText(path);

        var json:CharJson;
        rawJson = AdobeAtlasLayout.stripBom(rawJson).trim();
		if (rawJson.startsWith("{"))
			json = cast Json.parse(rawJson);
		else
			json = cast parseTxt(rawJson);

        atlasLoadError = null;
        try {
            setCharacterGraphic(prepareGraphic(json.spritePath, json.atlasType, json.atlasSize));
        } catch (e:Dynamic) {
            var mode = json.atlasType == null ? "" : json.atlasType.toLowerCase();
            var adobe = mode == "adobe" || mode == "animate" || mode == "atlas"
                || (mode == "" && CharacterAtlasSource.locate(json.spritePath) != null);
            if (!adobe || debugMode) throw e;
            atlasLoadError = Std.string(e);
            CharacterAdobeAtlas.report("Error loading character " + character + ": " + atlasLoadError);
            // Keep PlayState alive with a visible diagnostic placeholder.
            // Animation names still exist for scripts and the note pipeline.
            var graphic = FlxGraphic.fromBitmapData(new BitmapData(96,128,true,0xFF71344C),true);
            var missingFrames = new FlxAtlasFrames(graphic);
            missingFrames.addAtlasFrame(FlxRect.get(0,0,96,128),FlxPoint.get(96,128),FlxPoint.get(),"missing");
            setCharacterGraphic({frames:missingFrames,adobe:null,format:"adobe"});
        }
        atlasSize = json.atlasSize;
		imageFile = json.spritePath;

		cameraOffset = json.cameraOffset;
		characterOffset = json.characterOffset;

		goofyAntialiasing = json.antialiasing;
		antialiasing = json.antialiasing;
		singDuration = json.singDuration;

		healthIcon = json.healthIcon;
		originalFlipX = json.flipX;
		flipX = json.flipX;

        animationsArray = json.animations == null ? [] : json.animations;
        if (atlasLoadError != null) {
            animation.add("idle",[0],24,true);
            for (a in animationsArray) if (a != null && a.anim != null && a.anim != "idle")
                animation.add(a.anim,[0],24,true);
        } else for (anim in animationsArray) installCharacterAnimation(anim);
        if (adobeAtlas != null && animation.getByName("idle") == null
            && (animation.getByName("danceLeft") == null || animation.getByName("danceRight") == null)) {
            // Missing/misspelled label must not leave the gameplay controller null.
            var fallback:Array<Int> = adobeAtlas.animationFrames("timeline", []);
            if (fallback.length > 0) animation.add("idle", fallback, 24, true);
        }

        jsonScale = Math.isFinite(json.scale) && json.scale > 0 ? json.scale : 1;
        if (adobeAtlas != null) {
            scale.set(jsonScale, jsonScale);
            updateHitbox();
        } else if (jsonScale != 1) {
            setGraphicSize(Std.int(width * jsonScale));
            updateHitbox();
        }
    }

    /** All editor and gameplay callers use this same resolver. */
    public static function prepareGraphic(key:String, ?type:String, ?size:Array<Float>):CharacterGraphic {
        var mode = type == null ? "" : type.toLowerCase();
        if (mode != "sparrow" && mode != "packer" && mode != "spritesheet") {
            var root = CharacterAtlasSource.locate(key);
            if (root != null) {
                var atlas = new CharacterAdobeAtlas(root, size);
                return {frames:atlas.driverFrames, adobe:atlas, format:"adobe"};
            }
            if (mode == "adobe" || mode == "animate" || mode == "atlas")
                throw "Missing Animation.json in images/" + key;
        }
        var result = resolveAtlas(key);
        if (result == null || result.frames.length == 0) throw "Missing sprite atlas: " + key;
        return {frames:result, adobe:null, format:mode == "sparrow" || mode == "packer" || mode == "spritesheet" ? mode : null};
    }

    public function setCharacterGraphic(graphic:CharacterGraphic):Void {
        var old = adobeAtlas;
        adobeAtlas = graphic.adobe;
        atlasType = adobeAtlas == null ? graphic.format : "adobe";
        frames = graphic.frames;
        if (old != null && old != adobeAtlas) old.destroy();
    }

    public function installCharacterAnimation(a:AnimStuff):Void {
        if (a == null || a.anim == null || a.name == null) return;
        if (a.offsets != null && a.offsets.length > 1)
            addOffset(a.anim, a.offsets[0], a.offsets[1]);
        if (adobeAtlas != null) {
            var slots = adobeAtlas.animationFrames(a.name, a.indices);
            if (slots.length == 0) {
                Logger.warn("Character " + curCharacter + ": animation " + a.anim + " has unknown atlas label/symbol or invalid indices: " + a.name);
                return;
            }
            animation.add(a.anim, slots, a.fps, a.loop);
        } else if (a.indices != null && a.indices.length > 0) {
            animation.addByIndices(a.anim, a.name, a.indices, "", a.fps, a.loop);
        } else {
            animation.addByPrefix(a.anim, a.name, a.fps, a.loop);
        }
    }

    public function countAnimationFrames(name:String):Int {
        if (name == null || name == "" || frames == null) return 0;
        if (adobeAtlas != null) return adobeAtlas.frameCount(name);
        var count = 0;
        for (frame in frames.frames)
            if (frame.name != null && frame.name.startsWith(name)) count++;
        return count;
    }

    public function cameraPoseBounds(out:FlxRect):Void {
        if (adobeAtlas != null) {
            var idle = animation.getByName("idle");
            var current = animation.curAnim;
            var slot = idle != null && idle.frames.length > 0 ? idle.frames[0]
                : current != null && current.frames.length > 0 ? current.frames[current.curFrame] : 0;
            if (adobeAtlas.poseWorldBounds(this,slot,out)) return;
        }
        // Ordinary Sparrow sprites can have a large virtual canvas and
        // animation offsets. Measure the drawn rectangle, not the hitbox.
        if (frame != null && frame.sourceSize.x > 0 && frame.sourceSize.y > 0 && angle == 0) {
            var trimX = frame.offset.x;
            var trimY = frame.offset.y;
            var trimW = frame.frame.width;
            var trimH = frame.frame.height;
            if (trimX < 0 || trimY < 0 || trimX + trimW > frame.sourceSize.x
                || trimY + trimH > frame.sourceSize.y) {
                trimX = trimY = 0;
                trimW = frame.sourceSize.x;
                trimH = frame.sourceSize.y;
            }
            if (flipX) trimX = frame.sourceSize.x - trimX - trimW;
            if (flipY) trimY = frame.sourceSize.y - trimY - trimH;
            var drawX = x - offset.x + origin.x + (trimX - origin.x) * scale.x;
            var drawY = y - offset.y + origin.y + (trimY - origin.y) * scale.y;
            out.set(drawX,drawY,Math.max(1,trimW * scale.x),Math.max(1,trimH * scale.y));
            return;
        }
        out.set(x,y,Math.max(1,width),Math.max(1,height));
    }

    override public function draw():Void {
        if (adobeAtlas == null) {
            super.draw();
            return;
        }
        var a = animation.curAnim;
        var slot = a != null && a.frames.length > 0 ? a.frames[a.curFrame] : 0;
        adobeAtlas.renderPose(this, slot);
    }

    override public function destroy():Void {
        if (adobeAtlas != null) {
            adobeAtlas.destroy();
            adobeAtlas = null;
        }
        super.destroy();
    }

	/** Resolve the same atlas in gameplay and in the character editor. */
	public static function resolveAtlas(key:String):FlxAtlasFrames {
		#if sys
		var xml = ModPaths.modFolder("images/" + key + ".xml");
		if (ModPaths.exists(xml)) return Paths.getSparrowAtlas(key);
		var packer = ModPaths.modFolder("images/" + key + ".txt");
		if (ModPaths.exists(packer))
			return FlxAtlasFrames.fromSpriteSheetPacker(Paths.image(key), ModPaths.readContent(packer));
		#end
		if (Assets.exists(Paths.file("images/" + key + ".xml", TEXT, "shared")))
			return Paths.getSparrowAtlas(key, "shared");
		if (Assets.exists(Paths.file("images/" + key + ".txt", TEXT, "shared")))
			return Paths.getPackerAtlas(key, "shared");
		if (Assets.exists(Paths.file("images/" + key + ".txt", TEXT)))
			return Paths.getPackerAtlas(key);
		return system.StageAssets.atlas(key);
	}

	public static function parseTxt(rawTxt:String):CharJson {
		var lines = rawTxt.split("\n");
		var json:CharJson = {
			animations: [],
			spritePath: "",
			healthIcon: "",
			scale: 1,
			flipX: false,
			antialiasing: false,
			singDuration: 4,
			cameraOffset: [0,0],
			characterOffset: [0,0]
		};
	
		for (line in lines) {
			var parts = line.split("=");
			if (parts.length < 2) continue;

			var key = parts[0].trim();
			var value = parts[1].trim();

			switch (key) {
                case "spritePath": json.spritePath = value;
                case "atlasType": json.atlasType = value;
                case "atlasSize": json.atlasSize = value.split(":").map(Std.parseFloat);
				case "healthIcon": json.healthIcon = value;
				case "scale": json.scale = Std.parseFloat(value);
				case "flipX": json.flipX = CoolUtil.parseBool(value);
				case "antialiasing": json.antialiasing = CoolUtil.parseBool(value);
				case "singDuration": json.singDuration = Std.parseFloat(value);
				case "cameraOffset":
					var offsetParts = value.split(":");
					json.cameraOffset = [Std.parseFloat(offsetParts[0]), Std.parseFloat(offsetParts[1])];
				case "characterOffset":
					var offsetParts = value.split(":");
					json.characterOffset = [Std.parseFloat(offsetParts[0]), Std.parseFloat(offsetParts[1])];
				case "animation":
					var animParts = value.split(",");
					if (animParts.length >= 5) {
						var anim:AnimStuff = {
							anim: animParts[0].trim(),
							name: animParts[1].trim(),
							fps: Std.parseInt(animParts[2].trim()),
							loop: CoolUtil.parseBool(animParts[3].trim()),
							offsets: animParts[4].trim().split(":").map(Std.parseInt),
							indices: []
						};

						if (animParts.length > 5 && animParts[5].trim() != "") {
							anim.indices = parseIndices(animParts[5].trim());
						}

						json.animations.push(anim);
					}
			}
		}
		return json;
	}

	public static function parseIndices(indicesString:String):Array<Int> {
		var newArray:Array<Int> = [];

		if (indicesString != "") {
			var parts = indicesString.split(" ");

			for (part in parts) {
				newArray.push(Std.parseInt(part));
			}
		}

		return newArray;
	}

	override function update(elapsed:Float)
	{
		if(!debugMode && animation.curAnim != null)
		{
            var handledBoundedAction = advanceBoundedAction(elapsed);
            // The common base advances the timer exactly once for every character.
            // Opponents dance autonomously; player idle is controlled by PlayState/input,
            // regardless of the character's id or whether the name begins with "bf".
            holdTimer = SingAnimationTiming.advance(holdTimer, elapsed, animation.curAnim.name);
            if (!isPlayer && canAutoAnim && !skipDance
                && SingAnimationTiming.canReturnToIdle(animation.curAnim.name, holdTimer,
                    Conductor.stepCrochet, singDuration, false, true)) {
                dance();
                holdTimer = 0;
            }

			switch(curCharacter)
			{
				case 'pico-speaker':
					if(animationNotes.length > 0 && Conductor.songPosition > animationNotes[0][0])
					{
						var noteData:Int = 1;
						if(animationNotes[0][1] > 2) noteData = 3;
	
						noteData += FlxG.random.int(0, 1);
						playAnim('shoot' + noteData, true);
						animationNotes.shift();
					}
					if(animation.curAnim.finished) playAnim(animation.curAnim.name, false, false, animation.curAnim.frames.length - 3);
			}
		
			if (curCharacter == "nene" && animation.curAnim != null && animation.curAnim.name == "idleKnife")
			{
				blinkTime -= elapsed;
			
				if (blinkTime <= 0)
				{
					playAnim("idleKnife", true);
					blinkTime = FlxG.random.float(BLINK_MIN, BLINK_MAX);
				}
			}

			switch (curCharacter)
			{
				case 'gf':
					if (animation.curAnim.name == 'hairFall' && animation.curAnim.finished)
						playAnim('danceRight');
			}

			if (!handledBoundedAction && animation.curAnim.finished
                && animation.getByName(animation.curAnim.name + '-loop') != null)
			{
                var next = animation.curAnim.name + "-loop";
                if (actionAnimation == animation.curAnim.name) playAction(next);
                else playAnim(next);
			}
		}

		super.update(elapsed);
	}

	private var danced:Bool = false;

	/**
	 * FOR GF DANCING SHIT
	 */
	public function dance()
	{
		if (!debugMode && !skipDance && canAutoAnim)
		{
			if (danceIdle)
			{
				danced = !danced;

				if (danced)
					playAnim('danceRight');
				else
					playAnim('danceLeft');
			}
			else if (animation.getByName('idle') != null)
			{
				if (curCharacter == 'tankman' && PlayState.SONG != null && PlayState.SONG.song.toLowerCase() == 'stress' && PlayState.tankmangood == 1)
					playAnim('singDOWN-alt');
				else
					playAnim('idle');
			}
		}
	}

	function loadMappedAnims():Void
	{
		var noteData:Array<SwagSection> = Song.loadFromJson('picospeaker', Paths.formatToSongPath(PlayState.SONG.song)).notes;
		for (section in noteData) {
			for (songNotes in section.sectionNotes) {
				animationNotes.push(songNotes);
			}
		}
		TankmenBG.animationNotes = animationNotes;
		animationNotes.sort(sortAnims);
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);
	}

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;

	public function recalculateDanceIdle()
	{
		var lastDanceIdle:Bool = danceIdle;

		danceIdle = (animation.getByName('danceLeft') != null && animation.getByName('danceRight') != null);

		if(settingCharacterUp)
		{
			danceEveryNumBeats = (danceIdle ? 1 : 2);
		}
		else if(lastDanceIdle != danceIdle)
		{
			var calc:Float = danceEveryNumBeats;
			if(danceIdle)
				calc /= 2;
			else
				calc *= 2;

			danceEveryNumBeats = Math.round(Math.max(calc, 1));
		}

		settingCharacterUp = false;
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
        if (adobeAtlas != null && animation.getByName(AnimName) == null) return;
        releaseAction();
		animation.play(AnimName, Force, Reversed, Frame);

		var daOffset = animOffsets.get(AnimName);
		if (animOffsets.exists(AnimName))
		{
			offset.set(daOffset[0], daOffset[1]);
		}
		else
			offset.set(0, 0);

		if (curCharacter == 'gf')
		{
			if (AnimName == 'singLEFT')
			{
				danced = true;
			}
			else if (AnimName == 'singRIGHT')
			{
				danced = false;
			}

			if (AnimName == 'singUP' || AnimName == 'singDOWN')
			{
				danced = !danced;
			}
		}
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}
}

typedef CharacterGraphic = {
    var frames:FlxAtlasFrames;
    var adobe:CharacterAdobeAtlas;
    var ?format:String;
}

typedef CharJson = {
    var ?atlasType:String;
    var ?atlasSize:Array<Float>;
	var animations:Array<AnimStuff>;
	var spritePath:String;
	var healthIcon:String;
	var scale:Float;
	var flipX:Bool;
	var antialiasing:Bool;
	var singDuration:Float;
	var cameraOffset:Array<Float>;
	var characterOffset:Array<Float>;
}

typedef AnimStuff = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
}
