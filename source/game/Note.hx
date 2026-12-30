package game;

import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.math.FlxMath;
import flixel.util.FlxColor;

using StringTools;

class Note extends FlxSprite
{
	public var strumTime:Float = 0;

	public var mustPress:Bool = false;
	public var noteData:Int = 0;
	public var canBeHit:Bool = false;
	public var tooLate:Bool = false;
	public var wasGoodHit:Bool = false;
	public var ignoreNote:Bool = false;
	public var missed:Bool = false;
	public var prevNote:Note;

	public var sustainLength:Float = 0;
	public var isSustainNote:Bool = false;

	public var sustainParent:Note;
	public var sustainChildren:Array<Note> = [];

	public var noteScore:Float = 1;
	public var originalHeightForCalcs:Float = 6;

	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
    #if sys
    // Tracks only rotation contributed by the native Python modchart.
    public var pythonAngleOffset:Float = 0;
    #end

	private var earlyHitMult:Float = 0.5;

	public var noteType:String = '';
	static var noteJsonMap:Map<String, NoteJson> = new Map();

	public var belongsToSection:Int = 0;

    public var noteSkin(default, null):NoteSkin;
    public var hasTypeVisual(default, null):Bool = false;
    var noteStage:String;
    var sustainStretch:Float = 1;
    var sustainSpacing:Float = 0;
    var sustainSpeed:Float = 1;
    var segmentDuration:Float = 0;
    // Draw-only transforms leave hitboxes, judgement and external scripts alone.
    public var modifierScale:Float=1;
    public var modifierAngle:Float=0;
    public var modifierAlpha:Float=1;
    var modifierSustain:Bool=false;
    var savedSustainScale:Float=1;
    var savedSustainFlip:Bool=false;
    var savedSustainOffsetX:Float=0;
    var savedSustainOffsetY:Float=0;

    public function fitModifierSustain(length:Float, down:Bool):Void {
        if (!isSustainNote) return;
        if (!modifierSustain) {
            modifierSustain=true;
            savedSustainScale=scale.y;
            savedSustainFlip=flipY;
            savedSustainOffsetX=offsetX;
            savedSustainOffsetY=offsetY;
        }
        var target=Math.max(0.001,length/Math.max(1,frameHeight));
        if (Math.abs(scale.y-target)>0.000001) {
            scale.y=target;
            updateHitbox();
        }
        flipY=down;
    }
    public function restoreModifierSustain():Void {
        if (!modifierSustain) return;
        modifierSustain=false;
        scale.y=savedSustainScale;
        flipY=savedSustainFlip;
        offsetX=savedSustainOffsetX;
        offsetY=savedSustainOffsetY;
        updateHitbox();
        clipRect=null;
    }
    override public function draw():Void {
        if (modifierScale==1 && modifierAngle==0 && modifierAlpha==1) {
            super.draw(); return;
        }
        var sx=scale.x; var sy=scale.y; var a=angle; var opacity=alpha;
        scale.set(sx*modifierScale,isSustainNote?sy:sy*modifierScale);
        if (!isSustainNote) angle+=modifierAngle;
        alpha*=modifierAlpha;
        super.draw();
        scale.set(sx,sy); angle=a; alpha=opacity;
    }


    public static function clearTypeCache():Void noteJsonMap = new Map();

    public function usesPixelArt():Bool
        return noteSkin == null && !hasTypeVisual && noteStage != null && noteStage.startsWith("school");

	public static var swagWidth:Float = 160 * 0.7;
	public static var PURP_NOTE:Int = 0;
	public static var GREEN_NOTE:Int = 2;
	public static var BLUE_NOTE:Int = 1;
	public static var RED_NOTE:Int = 3;

	public function new(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?noteType:String = "", ?visualStage:String, ?visualStepMs:Float, ?visualSpeed:Float, ?skin:NoteSkin)
	{
		super();

		if (prevNote == null)
			prevNote = this;

		this.prevNote = prevNote;
		isSustainNote = sustainNote;
		this.noteType = noteType;
        // An editor preview can choose a note skin without mutating PlayState globals.
        noteStage = visualStage == null ? PlayState.curStage : visualStage;

		x += (Config.middleScroll ? -278 : 48) + 50;
		// MAKE SURE ITS DEFINITELY OFF SCREEN?
		y -= 2000;
		this.strumTime = strumTime;

		this.noteData = noteData;
        if (isSustainNote && prevNote != this) segmentDuration = Math.max(0, strumTime - prevNote.strumTime);

		if (noteData != -1) {
			if (isSustainNote && !prevNote.isSustainNote) {
				sustainParent = prevNote;
				prevNote.sustainChildren.push(this);
			} else if (isSustainNote && prevNote.isSustainNote) {
				sustainParent = prevNote.sustainParent;
				sustainParent.sustainChildren.push(this);
			}
		}

		loadNoteJson(noteType); 

		var noteJson = noteJsonMap.get(noteType);
		if (noteJson != null) {
            hasTypeVisual = true;
			var spriteAntialiasing:Bool = true;
			var spriteScale:Float = 0;
			// Visual-only skins must not silently disable engine-owned combat notes.
			// An explicit isIgnoreNote field still takes precedence.
			var isIgnoreNote:Bool = PlayState.resolveCombatNoteType(noteType) == null;

			if (noteJson.antialiasing != null)
				spriteAntialiasing = noteJson.antialiasing;

			if (noteJson.isIgnoreNote != null)
				isIgnoreNote = noteJson.isIgnoreNote;

			if (noteJson.scale != null)
				spriteScale = noteJson.scale;

			frames = Paths.getSparrowAtlas(noteJson.spritePath);

			animation.addByPrefix('greenScroll', noteJson.animations.greenScroll);
			animation.addByPrefix('redScroll', noteJson.animations.redScroll);
			animation.addByPrefix('blueScroll', noteJson.animations.blueScroll);
			animation.addByPrefix('purpleScroll', noteJson.animations.purpleScroll);

			animation.addByPrefix('purpleholdend', noteJson.animations.purpleholdend);
			animation.addByPrefix('greenholdend', noteJson.animations.greenholdend);
			animation.addByPrefix('redholdend', noteJson.animations.redholdend);
			animation.addByPrefix('blueholdend', noteJson.animations.blueholdend);

			animation.addByPrefix('purplehold', noteJson.animations.purplehold);
			animation.addByPrefix('greenhold', noteJson.animations.greenhold);
			animation.addByPrefix('redhold', noteJson.animations.redhold);
			animation.addByPrefix('bluehold', noteJson.animations.bluehold);

			setGraphicSize(Std.int(width * (0.7 + spriteScale)));
			updateHitbox();
			antialiasing = spriteAntialiasing;
			ignoreNote = isIgnoreNote;

			if (isSustainNote && noteJson.alpha != null)
				alpha = noteJson.alpha;
        } else {
            noteSkin = skin;
            installVisual(skin);
        }

		switch (noteData)
		{
			case 0:
				x += swagWidth * 0;
				animation.play('purpleScroll');
			case 1:
				x += swagWidth * 1;
				animation.play('blueScroll');
			case 2:
				x += swagWidth * 2;
				animation.play('greenScroll');
			case 3:
				x += swagWidth * 3;
				animation.play('redScroll');
		}

		// Logger.log(prevNote);

		if (isSustainNote && prevNote != null)
		{
			noteScore * 0.2;
			alpha = 0.6;

			if(Config.downScroll) flipY = true;

			offsetX += width / 2;

			switch (noteData)
			{
				case 2:
					animation.play('greenholdend');
				case 3:
					animation.play('redholdend');
				case 1:
					animation.play('blueholdend');
				case 0:
					animation.play('purpleholdend');
			}

			updateHitbox();

			offsetX -= width / 2;

			if (noteSkin == null && noteStage != null && noteStage.startsWith("school"))
                offsetX += 30;

			if (prevNote.isSustainNote)
			{
				switch (prevNote.noteData)
				{
					case 0:
						prevNote.animation.play('purplehold');
					case 1:
						prevNote.animation.play('bluehold');
					case 2:
						prevNote.animation.play('greenhold');
					case 3:
						prevNote.animation.play('redhold');
				}

				var stepMs = visualStepMs == null ? Conductor.stepCrochet : visualStepMs;
				var scrollSpeed = visualSpeed == null ? PlayState.SONG.speed : visualSpeed;
				prevNote.sustainSpacing = stepMs;
                prevNote.sustainSpeed = scrollSpeed;
                prevNote.sustainStretch = stepMs / 100 * 1.5 * scrollSpeed;
                prevNote.stretchBody();
                prevNote.updateHitbox();
                if (prevNote.noteSkin != null) prevNote.alignSkin();
				// prevNote.setGraphicSize();
			}
		} else if(!isSustainNote) {
			earlyHitMult = 1;
		}
        if (noteSkin != null) alignSkin();
        x += offsetX;
	}

    function installVisual(skin:NoteSkin):Void {
        scale.set(1, 1);
        originalHeightForCalcs = 6;
        if (skin != null) {
            skin.defineNote(this);
            return;
        }
        var daStage:String = noteStage;

		    switch (daStage)
		    {
		    	case 'school' | 'schoolEvil':
                    antialiasing = false;
		    		loadGraphic(Paths.image('weeb/pixelUI/arrows-pixels'), true, 17, 17);

		    		animation.add('greenScroll', [6]);
		    		animation.add('redScroll', [7]);
		    		animation.add('blueScroll', [5]);
		    		animation.add('purpleScroll', [4]);

		    		if (isSustainNote)
		    		{
		    			loadGraphic(Paths.image('weeb/pixelUI/arrowEnds'), true, 7, 6);

		    			animation.add('purpleholdend', [4]);
		    			animation.add('greenholdend', [6]);
		    			animation.add('redholdend', [7]);
		    			animation.add('blueholdend', [5]);
    
		    			animation.add('purplehold', [0]);
		    			animation.add('greenhold', [2]);
		    			animation.add('redhold', [3]);
		    			animation.add('bluehold', [1]);
		    		}

		    		originalHeightForCalcs = height;
		    		setGraphicSize(Std.int(width * PlayState.daPixelZoom));
		    		updateHitbox();
		    	default:
		    		var stock = NoteSkin.stock();
                    frames = stock != null ? stock.atlas : Paths.getSparrowAtlas('NOTE_assets');

		    		animation.addByPrefix('greenScroll', 'green0');
		    		animation.addByPrefix('redScroll', 'red0');
		    		animation.addByPrefix('blueScroll', 'blue0');
		    		animation.addByPrefix('purpleScroll', 'purple0');

		    		animation.addByPrefix('purpleholdend', 'pruple end hold');
		    		animation.addByPrefix('greenholdend', 'green hold end');
		    		animation.addByPrefix('redholdend', 'red hold end');
		    		animation.addByPrefix('blueholdend', 'blue hold end');

		    		animation.addByPrefix('purplehold', 'purple hold piece');
		    		animation.addByPrefix('greenhold', 'green hold piece');
		    		animation.addByPrefix('redhold', 'red hold piece');
		    		animation.addByPrefix('bluehold', 'blue hold piece');

		    		setGraphicSize(Std.int(width * 0.7));
				    updateHitbox();
		    		antialiasing = true;
		    }
    }

    function stretchBody():Void {
        if (noteSkin != null && sustainSpacing > 0) {
            // A custom atlas can contain arbitrarily tall or short ribbon frames.
            // Match the distance between chart ticks, not the original atlas size.
            scale.y = Math.max(0.001, 0.45 * sustainSpacing * sustainSpeed / Math.max(1, frameHeight));
        } else {
            scale.y *= sustainStretch;
        }
    }

    /** Fit each custom sustain tick to the preceding time interval. */
    public function fitSkinSustain(speed:Float, force:Bool = false):Void {
        if ((!force && noteSkin == null) || !isSustainNote || segmentDuration <= 0) return;
        var target = Math.max(0.001, 0.45 * segmentDuration * speed / Math.max(1, frameHeight));
        if (Math.abs(scale.y - target) > 0.00001) {
            scale.y = target;
            alignSkin();
        }
    }

    function alignSkin():Void {
        updateHitbox();
        offsetX = (swagWidth - width) / 2;
        offsetY = isSustainNote ? 0 : (swagWidth - height) / 2;
    }

    /** Reload only visuals, preserving hit flags, type, time, and sustain links. */
    public function applyNoteSkin(skin:NoteSkin):Void {
        if (hasTypeVisual || noteSkin == skin) return;
        restoreModifierSustain();
        var anim = animation.curAnim == null ? colorsForLane() + "Scroll" : animation.curAnim.name;
        var wasFlipped = flipY;
        var oldAlpha = alpha;
        var oldColor = color;
        var oldX = x;
        var oldY = y;
        var oldOffsetX = offsetX;
        var oldOffsetY = offsetY;
        clipRect = null;
        // Clear all skin-specific animations even when both skins use one atlas.
        for (lane in NoteSkin.colors) for (suffix in ["Scroll", "hold", "holdend"]) {
            var name = lane + suffix;
            if (animation.getByName(name) != null) animation.remove(name);
        }
        noteSkin = skin;
        installVisual(skin);
        animation.play(anim, true);
        if (isSustainNote && !anim.endsWith("end")) stretchBody();
        updateHitbox();
        offsetX = 0;
        offsetY = 0;
        if (skin != null) alignSkin();
        else if (isSustainNote && usesPixelArt()) offsetX = 30;
        flipY = wasFlipped;
        alpha = oldAlpha;
        color = oldColor;
        x = oldX - oldOffsetX + offsetX;
        y = oldY - oldOffsetY + offsetY;
    }

    function colorsForLane():String return NoteSkin.colors[Std.int(Math.abs(noteData)) % 4];

    public function loadNoteJson(noteType:String):Void {
        if (noteType == null || noteType == "" || noteJsonMap.exists(noteType)) return;
        // A noteskin JSON has noteAnims/strumAnims, never legacy animations.
        // Cache misses too, so normal notes do not look up JSON every frame.
        noteJsonMap.set(noteType, null);
        if (!system.AssetCatalog.validRelative(noteType)) return;
        try {
            var path = system.AssetCatalog.dataPath("notes/" + noteType + ".json", true);
            if (path == null) return;
            var parsed:Dynamic = haxe.Json.parse(system.AssetCatalog.readText(path));
            if (parsed != null && Reflect.field(parsed, "animations") != null
                && Reflect.field(parsed, "noteAnims") == null && Reflect.field(parsed, "strumAnims") == null) {
                noteJsonMap.set(noteType, cast parsed);
                Logger.log("Note type visual loaded: " + noteType);
            }
        } catch (e:Dynamic) {
            Logger.warn("Note type " + noteType + ": " + e);
        }
    }

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (mustPress)
		{
			if (strumTime > Conductor.songPosition - Conductor.safeZoneOffset
				&& strumTime < Conductor.songPosition + (Conductor.safeZoneOffset * earlyHitMult))
				canBeHit = true;
			else
				canBeHit = false;

			if (strumTime < Conductor.songPosition - Conductor.safeZoneOffset && !wasGoodHit)
				tooLate = true;
		}
		else
		{
			canBeHit = false;

			if (strumTime <= Conductor.songPosition)
				wasGoodHit = true;
		}

		if (tooLate)
		{
			if (alpha > 0.3)
				alpha = 0.3;
		}
	}
}

typedef NoteJson = {
	var ?spritePath:String;
	var ?animations:NoteAnimations;
	var ?scale:Float;
	var ?alpha:Float;
	var ?antialiasing:Bool;
	var ?isIgnoreNote:Bool;
}

typedef NoteAnimations = {
	var greenScroll:String;
	var redScroll:String;
	var blueScroll:String;
	var purpleScroll:String;
	var purpleholdend:String;
	var greenholdend:String;
	var redholdend:String;
	var blueholdend:String;
	var purplehold:String;
	var greenhold:String;
	var redhold:String;
	var bluehold:String;
}
