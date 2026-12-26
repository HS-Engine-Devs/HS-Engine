package states;

#if desktop
import system.Discord.DiscordClient;
#end
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFrame;
import flixel.text.FlxText;
import openfl.utils.Assets;
import game.OptionValueAlphabet;
import system.AssetCatalog;
import system.FreeplayCatalog;
import system.Song.SwagSong;

using StringTools;

/** Refreshed classic Freeplay. The existing song lists and controls stay intact. */
class FreeplayState extends MusicBeatState
{
    static inline var BG:Int = 0xFF131A2B;
    static inline var PANEL:Int = 0xFF202C43;
    static inline var SURFACE:Int = 0xFF314665;
    static inline var INK:Int = 0xFFF4F6FE;
    static inline var MUTED:Int = 0xFFACBBD4;
    static inline var ACCENT:Int = 0xFF81E8F0;
    static inline var PURPLE:Int = 0xFFD8B1FA;
    static inline var ROW_HEIGHT:Int = 66;
    static inline var SONG_LABEL_HEIGHT:Float = 43;
    static inline var HEADER_LABEL_HEIGHT:Float = 52;
    static inline var ROW_ICON_SIZE:Int = 56;

    var songs:Array<SongMetadata> = [];
    var curSelected:Int = 0;
    var curDifficulty:Int = 0;
    var curDiffString:String = "normal";
    var curDiffArray:Array<String> = ["easy", "normal", "hard"];
    var grpSongs:FlxTypedGroup<Alphabet>;
    var iconArray:Array<HealthIcon> = [];
    var rows:Array<FreeplayRow> = [];
    var glyphAtlas:FlxAtlasFrames;
    var glyphFrames:Map<String, FlxFrame>;
    var listDirty:Bool = true;
    var firstRow:Int = 0;
    var rowX:Float;
    var rowY:Float;
    var rowW:Float;
    var highlight:FlxSprite;
    var highlightEdge:FlxSprite;
    var highlightTarget:Float = 0;
    var countText:FlxText;
    var emptyText:FlxText;
    var titleText:FlxText;
    var sourceText:FlxText;
    var scoreText:FlxText;
    // Use the very same local difficulty PNGs and arrow atlas as StoryMenuState.
    // The text is retained solely as a fallback for custom difficulties without art.
    var diffText:OptionValueAlphabet;
    var diffSprite:FlxSprite;
    var diffLeft:FlxSprite;
    var diffRight:FlxSprite;
    var diffLeftFallback:FlxText;
    var diffRightFallback:FlxText;
    var shownDifficulty:Null<String> = null;
    var diffMaxWidth:Float;
    var diffTargetY:Float = 0;
    var diffPop:Float = 0;
    var statusText:FlxText;
    var detailIcon:HealthIcon;
    var detailCharacter:String = "";
    var detailCenter:Float;
    var detailIconY:Float;
    var detailDiffY:Float;
    var leaving:Bool = false;

    #if PRELOAD_ALL
    // Preserve the original build flag's automatic instrumental preview,
    // but wait for the user to stop moving before opening another asset.
    var previewDelay:Float = -1;
    var previewSong:String = "";
    #end

    override function create()
    {
        loadCatalog();
        #if desktop
        DiscordClient.changePresence("In the Freeplay Menu", null);
        #end
        Logger.info("Freeplay catalog loaded: " + songs.length + " songs");

        if (FlxG.sound.music == null || !FlxG.sound.music.playing)
            FlxG.sound.playMusic(TitleState.freakyMenu, 0.7);
        buildUI();
        super.create();
        refreshCatalog();
        highlight.y = highlightTarget;
        highlightEdge.y = highlightTarget;
    }

    function loadCatalog():Void
    {
        try {
            for (line in CoolUtil.coolTextFile(Paths.txt("freeplaySonglist")))
                addLine(line, "");
        } catch (e:Dynamic) {
            Logger.warn("Freeplay base song list: " + e);
        }
        #if sys
        for (mod in ModPaths.getModFolders()) {
            if (!mod.enabled) continue;
            var path = ModPaths.modPath(mod.folder, "data/songList.txt");
            if (!ModPaths.exists(path)) continue;
            try {
                for (line in ModPaths.readContent(path).split("\n"))
                    addLine(line, mod.folder);
            } catch (e:Dynamic) {
                Logger.warn("Freeplay mod " + mod.folder + ": " + e);
            }
        }
        #end
    }

    function addLine(line:String, source:String):Void
    {
        var entry = FreeplayCatalog.parseLine(line, source);
        if (entry == null) return;
        songs.push(new SongMetadata(entry.name, entry.week, entry.character, entry.difficulties, entry.source));
    }

    public function addSong(songName:String, weekNum:Int, songCharacter:String, ?difficulties:Array<String>):Void
    {
        if (songName == null || songName.trim() == "") return;
        songs.push(new SongMetadata(songName, weekNum, songCharacter, difficulties));
        listDirty = true;
    }

    public function addWeek(songNames:Array<String>, weekNum:Int, ?songCharacters:Array<String>, ?difficulties:Array<String>):Void
    {
        if (songNames == null) return;
        for (i in 0...songNames.length) {
            var character = songCharacters != null && songCharacters.length > 0
                ? songCharacters[Std.int(Math.min(i, songCharacters.length - 1))] : "dad";
            addSong(songNames[i], weekNum, character, difficulties);
        }
    }

    function rect(x:Float, y:Float, w:Float, h:Float, color:Int):FlxSprite
    {
        var sprite = new FlxSprite(x, y).makeGraphic(Std.int(Math.max(1, w)), Std.int(Math.max(1, h)), 0xFFFFFFFF);
        sprite.color = color;
        sprite.scrollFactor.set();
        add(sprite);
        return sprite;
    }

    function label(x:Float, y:Float, w:Float, value:String, size:Int, color:Int = INK, align:String = "left"):FlxText
    {
        var item = new FlxText(x, y, w, value, size);
        item.setFormat(Paths.font("vcr.ttf"), size, color, align);
        item.scrollFactor.set();
        add(item);
        return item;
    }

    function alphabet(value:String, reserve:Int, maxWidth:Float, maxHeight:Float = 72):OptionValueAlphabet
    {
        var item = new OptionValueAlphabet(glyphAtlas, glyphFrames, value, reserve, maxWidth, maxHeight);
        item.scrollFactor.set();
        return item;
    }

    function buildUI():Void
    {
        var w = FlxG.width;
        var h = FlxG.height;
        var bg = new FlxSprite().loadGraphic(Paths.image("menuBGBlue"));
        bg.setGraphicSize(w, h);
        bg.updateHitbox();
        bg.scrollFactor.set();
        bg.antialiasing = true;
        add(bg);
        // Keep the existing FNF background artwork, softened beneath the UI.
        rect(0, 0, w, h, BG).alpha = 0.70;

        glyphAtlas = Paths.getSparrowAtlas("alphabet");
        glyphFrames = OptionValueAlphabet.buildGlyphMap(glyphAtlas, true);

        var header = alphabet("FREEPLAY", 8, 320, HEADER_LABEL_HEIGHT);
        header.setPosition(35, 26 + (HEADER_LABEL_HEIGHT - header.contentHeight) / 2);
        add(header);
        rect(35, 105, w - 70, 2, ACCENT).alpha = 0.8;
        label(w - 300, 58, 264, "ESC  BACK", 22, INK, "right");

        var margin = 35;
        var listW = Std.int(w * 0.61);
        var detailX = margin + listW + 22;
        var detailW = w - detailX - margin;
        var top = 124;
        var bottom = h - 48;

        rect(margin, top, listW, bottom - top, BG).alpha = 0.91;
        rect(detailX, top, detailW, bottom - top, PANEL).alpha = 0.95;
        rect(detailX, top, detailW, 4, ACCENT);

        countText = label(margin + 14, top + 8, listW - 28, "", 17, MUTED);
        rowX = margin + 10;
        rowY = top + 40;
        rowW = listW - 20;
        var rowCount = Std.int(Math.max(1, Math.floor((bottom - rowY - 5) / ROW_HEIGHT)));
        for (i in 0...rowCount)
            rect(rowX, rowY + i * ROW_HEIGHT + 3, rowW, ROW_HEIGHT - 6, PANEL);

        highlight = rect(rowX, rowY + 3, rowW, ROW_HEIGHT - 6, SURFACE);
        highlightEdge = rect(rowX, rowY + 3, 5, ROW_HEIGHT - 6, ACCENT);
        highlightTarget = highlight.y;

        // Pool the visible Alphabet glyphs instead of constructing all catalog entries.
        grpSongs = new FlxTypedGroup<Alphabet>();
        add(grpSongs);
        for (i in 0...rowCount) {
            var name = alphabet("", 24, rowW - 110, SONG_LABEL_HEIGHT);
            grpSongs.add(name);
            rows.push({index: -1, name: name, icon: null, character: "", targetY: rowY});
        }
        emptyText = label(rowX, rowY + 40, rowW, "No songs available", 25, MUTED, "center");

        var dx = detailX + 18;
        var dw = detailW - 36;
        detailCenter = detailX + detailW / 2;
        detailIconY = top + 100;
        sourceText = label(dx, top + 13, dw, "", 16, PURPLE, "center");
        titleText = label(dx, top + 40, dw, "", 26, INK, "center");

        var by = top + 248;
        rect(dx, by, dw, 2, SURFACE);
        label(dx, by + 12, dw, "DIFFICULTY", 17, MUTED, "center");
        detailDiffY = by + 75;
        diffMaxWidth = Math.max(1, dw - 108);
        diffSprite = new FlxSprite();
        diffSprite.antialiasing = true;
        diffSprite.scrollFactor.set();
        diffSprite.visible = false;
        add(diffSprite);
        diffText = alphabet("", 20, diffMaxWidth, 43);
        add(diffText);
        buildDifficultyArrows(dx, dw);

        rect(dx, by + 127, dw, 2, SURFACE);
        label(dx, by + 140, dw, "PERSONAL BEST", 17, MUTED, "center");
        scoreText = label(dx, by + 166, dw, "0", 40, INK, "center");

        rect(dx, bottom - 50, dw, 36, ACCENT);
        label(dx, bottom - 43, dw, "ENTER  PLAY", 19, BG, "center");
        statusText = label(margin, h - 40, w - 2 * margin, "", 14, INK, "center");
        label(margin, h - 21, w - 2 * margin, "UP/DOWN  SELECT     LEFT/RIGHT  DIFFICULTY     ENTER  PLAY     ESC  BACK", 14, MUTED, "center");
    }

    static function fitName(value:String, max:Int):String
        return value.length > max ? value.substr(0, max - 3) + "..." : value;

    function getSelected():SongMetadata
        return curSelected >= 0 && curSelected < songs.length ? songs[curSelected] : null;

    function refreshCatalog():Void
    {
        listDirty = false;
        curSelected = FreeplayCatalog.wrap(curSelected, songs.length);
        refreshRows();
        refreshSelection();
    }

    function refreshRows():Void
    {
        var lastFirst = firstRow;
        // Keep the selection comfortably within the visible list.
        firstRow = Std.int(Math.max(0, Math.min(curSelected - 2, Math.max(0, songs.length - rows.length))));
        var end = Std.int(Math.min(songs.length, firstRow + rows.length));

        countText.text = songs.length == 0 ? "SONGS  /  0" : "SONGS  /  " + (curSelected + 1) + " OF " + songs.length;
        emptyText.visible = songs.length == 0;
        highlight.visible = highlightEdge.visible = songs.length > 0;
        highlightTarget = rowY + (curSelected - firstRow) * ROW_HEIGHT + 3;
        // When the window changes, keep the highlight in the visible area.
        if (lastFirst != firstRow) {
            highlight.y = highlightTarget;
            highlightEdge.y = highlightTarget;
        }

        for (i in firstRow...end) {
            var row:FreeplayRow = null;
            // Keep rows that are already on screen; recycle only the entering row.
            for (candidate in rows) if (candidate.index == i) { row = candidate; break; }
            var isNew = row == null;
            if (isNew) {
                for (candidate in rows)
                    if (candidate.index < firstRow || candidate.index >= end) { row = candidate; break; }
            }
            if (row == null) continue;
            var song = songs[i];
            row.index = i;
            row.targetY = rowY + (i - firstRow) * ROW_HEIGHT;
            row.name.color = i == curSelected ? INK : MUTED;
            row.name.alpha = i == curSelected ? 1 : 0.76;
            row.name.changeText(FreeplayCatalog.displayName(song.songName).toUpperCase());
            row.name.x = rowX + (i == curSelected ? 23 : 17);
            var y = row.targetY + (ROW_HEIGHT - row.name.contentHeight) / 2;
            if (isNew || lastFirst != firstRow) row.name.y = y;
            updateRowIcon(row, song.songCharacter);
            if (row.icon != null) {
                row.icon.alpha = i == curSelected ? 1 : 0.66;
                row.icon.visible = true;
                row.icon.setPosition(rowX + rowW - ROW_ICON_SIZE - 17, row.targetY + (ROW_HEIGHT - ROW_ICON_SIZE) / 2);
            }
        }

        for (row in rows) {
            if (row.index >= firstRow && row.index < end) continue;
            row.index = -1;
            row.name.changeText("");
            if (row.icon != null) row.icon.visible = false;
        }
    }

    function createIcon(character:String, size:Int):HealthIcon
    {
        var icon:HealthIcon = null;
        try {
            icon = new HealthIcon(character);
        } catch (e:Dynamic) {
            Logger.warn("Freeplay icon " + character + ": " + e);
            try { icon = new HealthIcon("face"); } catch (_:Dynamic) {}
        }
        if (icon != null) {
            icon.setGraphicSize(size, size);
            icon.updateHitbox();
            add(icon);
        }
        return icon;
    }

    function updateRowIcon(row:FreeplayRow, character:String):Void
    {
        if (row.character == character) return;
        if (row.icon != null) {
            iconArray.remove(row.icon);
            remove(row.icon, true);
            row.icon.destroy();
        }
        row.character = character;
        row.icon = createIcon(character, ROW_ICON_SIZE);
        if (row.icon != null) iconArray.push(row.icon);
    }

    function updateDetailIcon(character:String):Void
    {
        if (character == detailCharacter) return;
        detailCharacter = character;
        if (detailIcon != null) {
            remove(detailIcon, true);
            detailIcon.destroy();
            detailIcon = null;
        }
        if (character == "") return;
        detailIcon = createIcon(character, 140);
        if (detailIcon != null)
            detailIcon.setPosition(detailCenter - detailIcon.width / 2, detailIconY);
    }

    function changeSelection(change:Int = 0):Void
    {
        if (songs.length == 0) return;
        var next = FreeplayCatalog.wrap(curSelected + change, songs.length);
        if (next == curSelected && change != 0) return;
        curSelected = next;
        if (change != 0) FlxG.sound.play(Paths.sound("scrollMenu"), 0.4);
        refreshRows();
        refreshSelection();
    }

    function refreshSelection():Void
    {
        var song = getSelected();
        if (song == null) {
            titleText.text = "No selection";
            sourceText.text = "";
            scoreText.text = "-";
            showDifficulty("");
            updateDetailIcon("");
            statusText.text = "No songs in the song list.";
            #if PRELOAD_ALL
            previewDelay = -1;
            #end
            return;
        }
        titleText.text = fitName(FreeplayCatalog.displayName(song.songName), 36);
        titleText.size = titleText.text.length > 22 ? 19 : 26;
        sourceText.text = song.source == "" ? "WEEK " + song.week : fitName(song.source, 30);
        curDiffArray = song.difficulties;
        curDifficulty = FreeplayCatalog.difficultyIndex(curDiffArray, curDiffString);
        changeDiff();
        updateDetailIcon(song.songCharacter);
        statusText.text = "";
        #if PRELOAD_ALL
        previewDelay = 0.3;
        #end
    }

    function buildDifficultyArrows(x:Float, width:Float):Void
    {
        var atlas:FlxAtlasFrames = null;
        try {
            atlas = Paths.getSparrowAtlas("campaign_menu_UI_assets");
        } catch (e:Dynamic) {
            Logger.warn("Freeplay difficulty arrows: " + e);
        }
        var leftCenter = x + 24;
        var rightCenter = x + width - 24;
        if (atlas != null) {
            diffLeft = createDifficultyArrow(atlas, "left", leftCenter);
            diffRight = createDifficultyArrow(atlas, "right", rightCenter);
        }
        // A missing custom atlas must not make the selector unusable.
        if (diffLeft == null)
            diffLeftFallback = label(leftCenter - 22, detailDiffY - 18, 44, "<", 28, ACCENT, "center");
        if (diffRight == null)
            diffRightFallback = label(rightCenter - 22, detailDiffY - 18, 44, ">", 28, ACCENT, "center");
    }

    function createDifficultyArrow(atlas:FlxAtlasFrames, direction:String, centerX:Float):FlxSprite
    {
        var arrow = new FlxSprite();
        try {
            arrow.frames = atlas;
            arrow.animation.addByPrefix("idle", "arrow " + direction);
            arrow.animation.addByPrefix("press", "arrow push " + direction, 24, false);
            if (arrow.animation.getByName("idle") == null)
                throw "Missing arrow " + direction;
            arrow.animation.play("idle");
            var fit = Math.min(1, Math.min(45 / Math.max(1, arrow.frameWidth), 46 / Math.max(1, arrow.frameHeight)));
            arrow.scale.set(fit, fit);
            arrow.updateHitbox();
            arrow.setPosition(centerX - arrow.width / 2, detailDiffY - arrow.height / 2);
            arrow.antialiasing = true;
            arrow.scrollFactor.set();
            add(arrow);
            return arrow;
        } catch (e:Dynamic) {
            arrow.destroy();
            Logger.warn("Freeplay difficulty arrow " + direction + ": " + e);
            return null;
        }
    }

    function updateDifficultyArrow(arrow:FlxSprite, fallback:FlxText, pressed:Bool, enabled:Bool):Void
    {
        if (arrow != null) {
            arrow.visible = enabled;
            if (enabled)
                arrow.animation.play(pressed && arrow.animation.getByName("press") != null ? "press" : "idle");
        }
        if (fallback != null) {
            fallback.visible = enabled;
            fallback.color = pressed ? INK : ACCENT;
        }
    }

    function showDifficulty(name:String):Void
    {
        // Do not reload the same graphic when browsing songs of the same difficulty.
        if (shownDifficulty == name) return;
        shownDifficulty = name;
        diffSprite.visible = false;
        diffPop = 0;
        if (name != "") {
            try {
                var asset:Dynamic = Paths.image("difficulties/" + name);
                // Paths.image returns a local mod FlxGraphic or an embedded asset ID.
                if (asset != null && (!Std.isOfType(asset, String) || Assets.exists(cast asset))) {
                    diffSprite.loadGraphic(asset);
                    if (diffSprite.frameWidth > 0 && diffSprite.frameHeight > 0) {
                        var fit = Math.min(1, Math.min(diffMaxWidth / diffSprite.frameWidth, 54 / diffSprite.frameHeight));
                        diffSprite.scale.set(fit, fit);
                        diffSprite.updateHitbox();
                        diffSprite.x = detailCenter - diffSprite.width / 2;
                        diffTargetY = detailDiffY - diffSprite.height / 2;
                        diffSprite.y = diffTargetY - 9;
                        diffSprite.alpha = 0.25;
                        diffPop = 1;
                        diffSprite.visible = true;
                        diffText.changeText("");
                        return;
                    }
                }
            } catch (e:Dynamic) {
                Logger.warn("Freeplay difficulty art " + name + ": " + e);
            }
        }
        diffText.changeText(name == "" ? "-" : name.toUpperCase());
        diffText.setPosition(detailCenter - diffText.contentWidth / 2, detailDiffY - diffText.contentHeight / 2);
    }

    function changeDiff(change:Int = 0):Void
    {
        var song = getSelected();
        if (song == null) return;
        curDifficulty = FreeplayCatalog.wrap(curDifficulty + change, curDiffArray.length);
        curDiffString = curDiffArray[curDifficulty];
        showDifficulty(curDiffString);

        // Highscore.getScore writes an empty score to disk for missing keys.
        // The menu needs read-only access, immediately, on the very first frame.
        var key = Highscore.formatSong(song.songName, curDiffString);
        var best:Int = Highscore.songScores.exists(key) ? Highscore.songScores.get(key) : 0;
        scoreText.text = Std.string(best);
    }

    function launch():Void
    {
        var song = getSelected();
        if (song == null || leaving) return;
        var folder = song.songName.toLowerCase();
        var chart = Highscore.formatSong(folder, curDiffString);
        var path = AssetCatalog.dataPath("charts/" + folder + "/" + chart + ".json", true);
        if (path == null) {
            Logger.warn("Missing chart: " + folder + "/" + chart + ".json");
            statusText.text = "Missing chart for this difficulty.";
            openSubState(new substates.MissingFileSubstate(chart));
            return;
        }
        var data:SwagSong;
        try {
            var raw = AssetCatalog.readText(path).trim();
            // The old parser could loop forever if the file lacked a closing brace.
            var end = raw.lastIndexOf("}");
            if (end < 0) throw "Empty or invalid JSON";
            data = Song.parseJSONshit(raw.substr(0, end + 1));
            if (data == null || data.song == null || data.notes == null || !Math.isFinite(data.bpm) || data.bpm <= 0)
                throw "Invalid song data";
        } catch (e:Dynamic) {
            Logger.warn("Freeplay chart " + path + ": " + e);
            statusText.text = "Invalid chart — check the developer console.";
            return;
        }
        leaving = true;
        PlayState.SONG = data;
        PlayState.isStoryMode = false;
        PlayState.storyDifficultyText = curDiffString.toUpperCase();
        PlayState.storyWeek = song.week;
        Logger.info("Freeplay: " + song.songName + " / " + curDiffString + " (" + path + ")");
        LoadingState.loadAndSwitchState(new PlayState());
    }

    override function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (listDirty) refreshCatalog();
        // Frame-rate-independent selection movement.
        var blend = 1 - Math.exp(-22 * elapsed);
        highlight.y += (highlightTarget - highlight.y) * blend;
        highlightEdge.y = highlight.y;

        // Like the Story selector, give a new difficulty a short upward pop.
        if (diffSprite.visible && diffPop > 0) {
            diffPop = Math.max(0, diffPop - elapsed / 0.11);
            diffSprite.y = diffTargetY - 9 * diffPop;
            diffSprite.alpha = 1 - 0.75 * diffPop;
        }
        var hasSong = songs.length > 0;
        var canMove = !leaving && !system.StateTransition.isBusy() && subState == null;
        updateDifficultyArrow(diffLeft, diffLeftFallback, canMove && controls.LEFT, hasSong);
        updateDifficultyArrow(diffRight, diffRightFallback, canMove && controls.RIGHT, hasSong);

        if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.7)
            FlxG.sound.music.volume = Math.min(0.7, FlxG.sound.music.volume + 0.5 * elapsed);

        if (leaving || system.StateTransition.isBusy() || subState != null) return;
        if (controls.UP_P) changeSelection(-1);
        if (controls.DOWN_P) changeSelection(1);
        if (controls.LEFT_P) changeDiff(-1);
        if (controls.RIGHT_P) changeDiff(1);
        if (controls.BACK) {
            leaving = true;
            #if PRELOAD_ALL
            // Do not leak the selected instrumental into another menu.
            if (previewSong != "") FlxG.sound.playMusic(TitleState.freakyMenu, 0.7);
            #end
            system.MenuRouter.open(this);
            return;
        }
        if (controls.ACCEPT) { launch(); if (leaving) return; }

        #if PRELOAD_ALL
        if (previewDelay >= 0) {
            previewDelay -= elapsed;
            if (previewDelay <= 0) {
                previewDelay = -1;
                var song = getSelected();
                if (song != null && song.songName != previewSong) {
                    try {
                        FlxG.sound.playMusic(Paths.inst(song.songName), 0);
                        previewSong = song.songName;
                    } catch (e:Dynamic) {
                        Logger.warn("Freeplay instrumental: " + e);
                    }
                }
            }
        }
        #end
    }
}

private typedef FreeplayRow = {
    var index:Int;
    var name:OptionValueAlphabet;
    var icon:HealthIcon;
    var character:String;
    var targetY:Float;
}

class SongMetadata
{
    public var songName:String;
    public var week:Int;
    public var songCharacter:String;
    public var difficulties:Array<String>;
    public var source:String;

    public function new(song:String, week:Int, songCharacter:String, ?difficulties:Array<String>, source:String = "")
    {
        this.songName = song;
        this.week = week;
        this.songCharacter = songCharacter == null || songCharacter == "" ? "face" : songCharacter;
        this.difficulties = FreeplayCatalog.difficulties(difficulties);
        this.source = source;
    }
}
