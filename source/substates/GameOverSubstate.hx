package substates;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import system.GameOverAssets;
import system.GameOverProfile;
import system.GameOverProfile.GameOverPropProfile;
import system.StageAssets;
import system.StateTransition;

/** The screen owns its animation/audio lifecycle. Profiles contain the art
    and timing, gameplay and substate scripts provide optional custom behavior. */
class GameOverSubstate extends MusicBeatSubstate
{
    public var bf:Boyfriend;
    public var camFollow:FlxObject;
    public var deathCamera:FlxCamera;
    public var profile(default, null):GameOverProfile;
    public var phase(default, null):String = "intro";
    public var isEnding(default, null):Bool = false;
    public var daBf(default, null):String = "";

    // Compatibility aliases for existing Philly game-over scripts.
    public var retryButton:FlxSprite;
    public var nene:FlxSprite;

    var game:PlayState;
    var startX:Float;
    var startY:Float;
    var companionX:Float;
    var companionY:Float;
    var companionExists:Bool = false;
    var deathAge:Float = 0;
    var following:Bool = false;
    var disposed:Bool = false;
    var loadedProps:Array<DeathProp> = [];
    var propMap:Map<String, FlxSprite> = new Map();
    var lossAudio:FlxSound;
    var loopAudio:FlxSound;
    var voiceAudio:FlxSound;
    var confirmAudio:FlxSound;
    var retryTimer:FlxTimer;
    var introName:String = "";
    var loopName:String = "";

    public function new(x:Float, y:Float)
    {
        super();
        startX = x;
        startY = y;
        game = PlayState.instance;
        // The parent passed screen-space coordinates. Capture GF before
        // resetting scroll so introductory sprites share that coordinate space.
        if (game != null && game.gf != null) {
            var point = game.gf.getScreenPosition();
            companionX = point.x;
            companionY = point.y;
            companionExists = true;
            point.put();
        }
    }

    override function create():Void
    {
        var song = PlayState.SONG == null ? "" : Paths.formatToSongPath(PlayState.SONG.song);
        var stage = PlayState.curStage;
        var player = game != null && game.boyfriend != null ? game.boyfriend.curCharacter
            : PlayState.SONG != null ? PlayState.SONG.player1 : "bf";
        var hasDeath = game != null && game.boyfriend != null
            && game.boyfriend.animation.getByName("firstDeath") != null
            && game.boyfriend.animation.getByName("deathLoop") != null;
        var fallback = GameOverProfile.legacy(stage, song, PlayState.storyWeek, hasDeath ? player : null);
        profile = GameOverProfile.legacy(stage, song, PlayState.storyWeek, hasDeath ? player : null);
        GameOverAssets.loadProfile(profile, stage, player, song);

        #if sys
        if (game != null) {
            // Runs after the old gameplay gameOver() hook, but before any
            // character, sound or prop has been constructed.
            game.callOnScripts("gameOverConfigure", [profile]);
        }
        #end

        Logger.info("Game over: " + song + " | stage=" + stage + " | character="
            + profile.character + " | position=" + Std.int(Conductor.songPosition) + " ms");

        Conductor.songPosition = 0;
        Conductor.clearTempoAutomation();
        Conductor.bpmChangeMap = [];
        Conductor.changeBPM(profile.bpm);
        if (FlxG.sound.music != null) {
            FlxG.sound.music.onComplete = null;
            FlxG.sound.music.stop();
        }

        deathCamera = FlxG.camera;
        cameras = [deathCamera];
        deathCamera.bgColor = profile.backgroundColor;
        if (profile.clearFilters) {
            deathCamera.setFilters([]);
            deathCamera.filtersEnabled = false;
        }
        deathCamera.scroll.set();
        deathCamera.target = null;
        if (profile.cameraZoom > 0) deathCamera.zoom = profile.cameraZoom;

        createCharacter(fallback.character);
        #if sys
        if (game != null) {
            game.setOnScripts("daBf", daBf);
            game.setOnScripts("gameOverState", this);
        }
        #end
        // Draw order is independent of the order of the JSON fields.
        for (spec in profile.props) if (spec.behindCharacter) createProp(spec);
        if (bf != null) add(bf);
        else createFallbackText();
        for (spec in profile.props) if (!spec.behindCharacter) createProp(spec);
        retryButton = getProp("retry");
        nene = getProp("knife");

        camFollow = new FlxObject(FlxG.width / 2, FlxG.height / 2, 1, 1);
        introName = playDeathAnimation(profile.introAnimation, "firstDeath");
        updateFocus();
        add(camFollow);
        if (profile.cameraFollowFrame == 0) followCharacter();

        revealProps(0, false);
        var sound = GameOverAssets.audio(profile.lossSound, profile.audioLibrary, false);
        lossAudio = playOneShot(sound, function() { lossAudio = null; });

        // MusicBeatSubstate loads the established data/substates script and
        // invokes create/createPost. Its hooks now see all initialized fields.
        super.create();
        notifyScripts("gameOverReady");
        if (introName == "") startDeathLoop();
    }

    function createCharacter(fallback:String):Void
    {
        var attempted:Array<String> = [];
        for (id in [profile.character, fallback, "bf"]) {
            if (id == null || attempted.indexOf(id) >= 0) continue;
            attempted.push(id);
            if (!GameOverAssets.characterExists(id)) {
                Logger.warn("Game over character not found: " + id);
                continue;
            }
            var candidate:Boyfriend = null;
            try {
                candidate = new Boyfriend(startX + profile.characterOffset[0], startY + profile.characterOffset[1], id);
                if (candidate.atlasLoadError != null) throw candidate.atlasLoadError;
                bf = candidate;
                daBf = id;
                // The screen, not normal player dance/hold logic, advances
                // death poses. FlxSprite's animation controller still updates.
                bf.debugMode = true;
                bf.skipDance = true;
                bf.danceLockout = true;
                return;
            } catch (e:Dynamic) {
                if (candidate != null) candidate.destroy();
                Logger.warn("Game over could not load character " + id + ": " + e);
            }
        }
        Logger.error("Game over: no usable character, enabling text fallback");
    }

    function createFallbackText():Void
    {
        var text = new FlxText(0, FlxG.height * 0.39, FlxG.width, "GAME OVER", 44);
        text.setFormat(Paths.font("vcr.ttf"), 44, FlxColor.WHITE, CENTER);
        text.scrollFactor.set();
        add(text);
        var hint = new FlxText(0, FlxG.height * 0.51, FlxG.width, "ENTER  Retry     |     ESC  Back", 20);
        hint.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, CENTER);
        hint.scrollFactor.set();
        add(hint);
    }

    function createProp(spec:GameOverPropProfile):Void
    {
        if (spec.anchor == "gf" && !companionExists) return;
        var sprite:FlxSprite = null;
        try {
            var x:Float = 0;
            var y:Float = 0;
            switch (spec.anchor) {
                case "gf": x = companionX; y = companionY;
                case "player":
                    x = bf == null ? startX : bf.x;
                    y = bf == null ? startY : bf.y;
                default:
            }
            sprite = new FlxSprite(x + spec.offset[0], y + spec.offset[1]);
            if (spec.animation != "" || spec.confirmAnimation != "") {
                var frames = StageAssets.atlas(spec.image);
                if (frames == null || frames.frames.length == 0) throw "Missing atlas";
                sprite.frames = frames;
                if (spec.animation != "") {
                    sprite.animation.addByPrefix("initial", spec.animation, spec.fps, spec.loop);
                    if (sprite.animation.getByName("initial") == null) throw "Missing animation: " + spec.animation;
                }
                if (spec.confirmAnimation != "") {
                    sprite.animation.addByPrefix("confirm", spec.confirmAnimation, spec.fps, false);
                    if (sprite.animation.getByName("confirm") == null)
                        Logger.warn("Game over prop " + spec.id + " missing confirm animation");
                }
            } else {
                sprite.loadGraphic(StageAssets.graphic(spec.image));
            }
            sprite.antialiasing = spec.antialiasing;
            sprite.scale.set(spec.scale, spec.scale);
            sprite.updateHitbox();
            if (spec.anchor == "screen") sprite.scrollFactor.set();
            sprite.visible = false;
            sprite.active = false;
            add(sprite);
            loadedProps.push({spec: spec, sprite: sprite, shown: false});
            propMap.set(spec.id, sprite);
        } catch (e:Dynamic) {
            if (sprite != null) sprite.destroy();
            Logger.warn("Game over prop " + spec.id + ": " + e);
        }
    }

    public function getProp(id:String):FlxSprite
        return propMap.get(id);

    function revealProps(frame:Int, force:Bool):Void
    {
        for (entry in loadedProps) {
            if (entry.shown || (!force && frame < entry.spec.showFrame)) continue;
            entry.shown = true;
            var sprite = entry.sprite;
            sprite.visible = true;
            sprite.active = true;
            if (sprite.animation.getByName("initial") != null) {
                sprite.animation.play("initial", true);
                sprite.centerOffsets();
            }
        }
    }

    function confirmProps():Void
    {
        for (entry in loadedProps) {
            var sprite = entry.sprite;
            if (sprite.animation.getByName("confirm") == null) continue;
            entry.shown = true;
            sprite.visible = true;
            sprite.active = true;
            sprite.animation.play("confirm", true);
            sprite.centerOffsets();
            sprite.x += entry.spec.confirmOffset[0];
            sprite.y += entry.spec.confirmOffset[1];
        }
    }

    function updateProps():Void
    {
        for (entry in loadedProps) {
            var sprite = entry.sprite;
            var anim = sprite.animation.curAnim;
            if (entry.spec.hideOnFinish && sprite.visible && anim != null
                && anim.name == "initial" && anim.finished) {
                sprite.visible = false;
                sprite.active = false;
            }
        }
    }

    /** Return the actually played animation or empty on a safe missing pose. */
    function playDeathAnimation(preferred:String, fallback:String):String
    {
        if (bf == null || preferred == null || preferred == "") return "";
        var name = preferred;
        if (bf.animation.getByName(name) == null) {
            Logger.warn("Game over: missing character animation " + name + " on " + daBf);
            name = fallback;
        }
        if (name == "" || bf.animation.getByName(name) == null) return "";
        bf.playAnim(name, true);
        return name;
    }

    function updateFocus():Void
    {
        if (camFollow == null || bf == null) return;
        var midpoint = bf.getGraphicMidpoint();
        camFollow.setPosition(midpoint.x + profile.cameraOffset[0], midpoint.y + profile.cameraOffset[1]);
        midpoint.put();
    }

    function followCharacter():Void
    {
        if (following || bf == null) return;
        following = true;
        updateFocus();
        deathCamera.follow(camFollow, LOCKON, profile.cameraLerp);
    }

    function startDeathLoop():Void
    {
        if (disposed || isEnding || phase != "intro") return;
        phase = "loop";
        followCharacter();
        revealProps(0, true);
        if (bf != null) bf.startedDeath = true;
        loopName = playDeathAnimation(profile.loopAnimation, "deathLoop");

        var voice:openfl.media.Sound = null;
        if (profile.voiceClips.length > 0)
            voice = GameOverAssets.audio(FlxG.random.getObject(profile.voiceClips), profile.audioLibrary, false);
        var music = GameOverAssets.audio(profile.loopMusic, profile.audioLibrary, true);
        if (music != null) {
            try {
                FlxG.sound.playMusic(music, voice == null ? profile.musicVolume
                    : Math.min(profile.musicVolume, profile.voiceDuckVolume), true);
                loopAudio = FlxG.sound.music;
            } catch (e:Dynamic) {
                Logger.warn("Game over could not start loop music: " + e);
            }
        }
        if (voice != null) {
            voiceAudio = playOneShot(voice, function() {
                voiceAudio = null;
                if (disposed || isEnding || loopAudio == null) return;
                if (profile.voiceFadeDuration <= 0) loopAudio.volume = profile.musicVolume;
                else loopAudio.fadeIn(profile.voiceFadeDuration, loopAudio.volume, profile.musicVolume);
            });
            if (voiceAudio == null && loopAudio != null) loopAudio.volume = profile.musicVolume;
        }
        Logger.info("Game over loop started");
        notifyScripts("gameOverLoop");
    }

    override function update(elapsed:Float):Void
    {
        if (disposed) return;
        if (loopAudio != null && loopAudio.playing) Conductor.songPosition = loopAudio.time;
        super.update(elapsed);
        if (disposed || isEnding) return;

        if (controls.BACK) {
            exitToMenu();
            return;
        }
        if (controls.ACCEPT) {
            retry();
            return;
        }
        updateProps();
        if (phase == "intro") {
            deathAge += elapsed;
            var anim = bf == null ? null : bf.animation.curAnim;
            if (anim != null && anim.name == introName) {
                if (anim.curFrame >= profile.cameraFollowFrame) followCharacter();
                revealProps(anim.curFrame, false);
            }
            // >= handles skipped frames. A missing, looped or broken intro
            // cannot strand the game over screen without the retry loop.
            if (anim == null || anim.name != introName || anim.finished || deathAge >= profile.introTimeout)
                startDeathLoop();
        } else if (phase == "loop" && bf != null && loopName != "") {
            var anim = bf.animation.curAnim;
            if (anim != null && anim.name == loopName && anim.finished && !anim.looped)
                bf.playAnim(loopName, true);
        }
    }

    function playOneShot(sound:openfl.media.Sound, onComplete:Void->Void):FlxSound
    {
        if (sound == null) return null;
        try {
            return FlxG.sound.play(sound, profile.sfxVolume, false, null, true, onComplete);
        } catch (e:Dynamic) {
            Logger.warn("Game over could not play sound: " + e);
            return null;
        }
    }

    function stopAudio():Void
    {
        if (voiceAudio != null) {
            voiceAudio.onComplete = null;
            voiceAudio.stop();
            voiceAudio = null;
        }
        if (lossAudio != null) {
            lossAudio.onComplete = null;
            lossAudio.stop();
            lossAudio = null;
        }
        if (loopAudio != null) {
            if (loopAudio.fadeTween != null) loopAudio.fadeTween.cancel();
            loopAudio.onComplete = null;
            loopAudio.stop();
            loopAudio = null;
        }
        if (confirmAudio != null) {
            confirmAudio.onComplete = null;
            confirmAudio.stop();
            confirmAudio = null;
        }
    }

    public function retry():Void
    {
        if (disposed || isEnding) return;
        isEnding = true;
        phase = "confirm";
        followCharacter();
        playDeathAnimation(profile.confirmAnimation, "deathConfirm");
        confirmProps();
        stopAudio();
        var sound = GameOverAssets.audio(profile.confirmSound, profile.audioLibrary, true);
        confirmAudio = playOneShot(sound, function() { confirmAudio = null; });
        Logger.info("Game over retry requested");
        notifyScripts("gameOverConfirm");

        if (profile.retryDelay <= 0) fadeForRetry();
        else retryTimer = new FlxTimer().start(profile.retryDelay, function(_) fadeForRetry());
    }

    function fadeForRetry():Void
    {
        if (disposed || phase != "confirm") return;
        phase = "leaving";
        if (profile.fadeDuration <= 0) restartSong();
        else deathCamera.fade(FlxColor.BLACK, profile.fadeDuration, false, restartSong, true);
    }

    function restartSong():Void
    {
        if (disposed || phase != "leaving" || FlxG.state != game) return;
        var next = game != null && game.chartTestMode ? game.newChartTest() : new PlayState();
        LoadingState.loadAndSwitchState(next, false, true);
    }

    public function exitToMenu():Void
    {
        if (disposed || isEnding) return;
        isEnding = true;
        phase = "leaving";
        stopAudio();
        PlayState.deathCounter = 0;
        PlayState.seenCutscene = false;
        Logger.info("Game over exit requested");
        notifyScripts("gameOverExit");
        if (game != null && game.chartTestMode) game.returnToChartEditor();
        else if (PlayState.isStoryMode) StateTransition.switchTo(new StoryMenuState());
        else StateTransition.switchTo(new FreeplayState());
    }

    // Compatibility with the former method name.
    public function endBullshit():Void
        retry();

    function notifyScripts(name:String):Void
    {
        #if sys
        if (game != null) game.callOnScripts(name, [this]);
        if (scriptSubstate != null) scriptSubstate.callFunction(name, [this]);
        #end
    }

    override function destroy():Void
    {
        disposed = true;
        if (retryTimer != null) {
            retryTimer.cancel();
            retryTimer = null;
        }
        stopAudio();
        propMap.clear();
        loadedProps = [];
        super.destroy();
    }
}

private typedef DeathProp = {
    var spec:GameOverPropProfile;
    var sprite:FlxSprite;
    var shown:Bool;
}
