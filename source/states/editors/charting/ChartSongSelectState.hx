package states.editors.charting;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.ui.FlxUIInputText;
import flixel.text.FlxText;
import flixel.ui.FlxButton;
import states.editors.EditorMenuState;
import states.editors.charting.ChartEditorCatalog.ChartFile;
import states.editors.charting.ChartEditorCatalog.ChartSongEntry;
import states.editors.charting.ChartEditorTheme as Theme;
import system.Song.SwagSong;

using StringTools;

private typedef SongRow = {
    var bg:FlxSprite;
    var name:FlxText;
    var info:FlxText;
}

/** Choose a real song and an installed difficulty before entering the editor. */
class ChartSongSelectState extends MusicBeatState {
    static var rememberedSong:String = "";
    static var rememberedFile:String = "";
    var catalog:Array<ChartSongEntry> = [];
    var filtered:Array<ChartSongEntry> = [];
    var rows:Array<SongRow> = [];
    var selected:Int = 0;
    var difficulty:Int = 0;
    var first:Int = 0;
    var filterText:String = "";
    var search:FlxUIInputText;
    var listed:FlxText;
    var page:FlxText;
    var selectedTitle:FlxText;
    var selectedDifficulty:FlxText;
    var selectedFile:FlxText;
    var selectedOrigin:FlxText;
    var status:FlxText;
    var openButton:FlxButton;
    var diffLeft:FlxButton;
    var diffRight:FlxButton;
    var loading:Bool = false;
    var leaving:Bool = false;
    var requestID:Int = 0;
    var loadSeconds:Float = 0;

    override function create():Void {
        #if desktop
        DiscordClient.changePresence("Selecting a chart", null);
        #end
        FlxG.mouse.visible = true;
        var w = FlxG.width;
        var h = FlxG.height;
        var margin = 28;
        var top = 108;
        var leftW = Std.int((w - margin * 2 - 18) * 0.56);
        var right = margin + leftW + 18;
        var rightW = w - margin - right;
        var panelH = h - top - 70;

        add(Theme.box(0, 0, w, h, Theme.BG, 0));
        add(Theme.box(0, 0, w, 86, Theme.PANEL, 0));
        add(Theme.box(0, 85, w, 1, Theme.BORDER, 0));
        add(Theme.box(margin, 20, 4, 44, Theme.ACCENT, 0));
        add(Theme.text(margin + 16, 15, w - 260, "SELECT CHART", 30));
        add(Theme.text(margin + 17, 53, w - 260, "Choose a song and difficulty", 14, Theme.MUTED));
        add(Theme.button(w - margin - 120, 25, 120, 36, "ESC Back", requestBack));

        add(Theme.box(margin, top, leftW, panelH));
        add(Theme.text(margin + 16, top + 12, leftW - 32, "SONG LIBRARY", 20));
        search = Theme.input(margin + 16, top + 50, leftW - 32, "", 16);
        add(search);
        add(Theme.text(margin + 16, top + 79, leftW - 32, "Search by song name", 12, Theme.MUTED));
        listed = Theme.text(margin + 16, top + 12, leftW - 32, "", 13, Theme.MUTED, "right");
        add(listed);

        var rowsY = top + 106;
        var rowH = 43;
        var count = Std.int(Math.max(1, Math.floor((panelH - 158) / rowH)));
        for (i in 0...count) {
            var y = rowsY + i * rowH;
            var bg = Theme.box(margin + 12, y, leftW - 24, rowH - 4, Theme.SURFACE, 0);
            var name = Theme.text(margin + 24, y + 9, leftW - 170, "", 16);
            name.wordWrap = false;
            var info = Theme.text(margin + leftW - 148, y + 12, 118, "", 12, Theme.MUTED, "right");
            add(bg);
            add(name);
            add(info);
            rows.push({bg:bg, name:name, info:info});
        }

        page = Theme.text(margin + 12, top + panelH - 37, leftW - 24, "", 12, Theme.MUTED, "center");
        add(page);
        add(Theme.button(margin + 12, top + panelH - 43, 82, 30, "Prev", function() moveSong(-rows.length)));
        add(Theme.button(margin + leftW - 94, top + panelH - 43, 82, 30, "Next", function() moveSong(rows.length)));

        add(Theme.box(right, top, rightW, panelH));
        add(Theme.text(right + 20, top + 15, rightW - 40, "CHART DETAILS", 19, Theme.MUTED));
        selectedTitle = Theme.text(right + 20, top + 52, rightW - 40, "", 27, Theme.TEXT);
        selectedTitle.wordWrap = false;
        add(selectedTitle);
        add(Theme.box(right + 20, top + 99, rightW - 40, 1, Theme.BORDER, 0));

        add(Theme.text(right + 20, top + 119, rightW - 40, "DIFFICULTY", 13, Theme.MUTED));
        add(Theme.box(right + 20, top + 145, rightW - 40, 52, Theme.BG, Theme.BORDER));
        selectedDifficulty = Theme.text(right + 72, top + 157, rightW - 144, "", 20, Theme.ACCENT, "center");
        selectedDifficulty.wordWrap = false;
        add(selectedDifficulty);
        diffLeft = Theme.button(right + 24, top + 151, 43, 40, "<", function() changeDifficulty(-1));
        diffRight = Theme.button(right + rightW - 67, top + 151, 43, 40, ">", function() changeDifficulty(1));
        add(diffLeft);
        add(diffRight);

        add(Theme.text(right + 20, top + 221, rightW - 40, "CHART FILE", 13, Theme.MUTED));
        selectedFile = Theme.text(right + 20, top + 246, rightW - 40, "", 16);
        add(selectedFile);
        add(Theme.text(right + 20, top + 305, rightW - 40, "SOURCE", 13, Theme.MUTED));
        selectedOrigin = Theme.text(right + 20, top + 330, rightW - 40, "", 17, Theme.PURPLE);
        selectedOrigin.wordWrap = false;
        add(selectedOrigin);

        openButton = Theme.button(right + 20, top + panelH - 66, rightW - 40, 46, "Open Chart", openSelected, "primary", 16);
        add(openButton);
        status = Theme.text(margin, h - 58, w - margin * 2, "", 14, Theme.MUTED);
        add(status);
        add(Theme.text(margin, h - 29, w - margin * 2,
            "UP / DOWN  Song     LEFT / RIGHT  Difficulty     ENTER  Open     ESC  Back", 12, Theme.MUTED, "right"));

        catalog = ChartEditorCatalog.scan();
        filterLibrary();
        super.create();
    }

    function filterLibrary():Void {
        var query = filterText.trim().toLowerCase().replace("_", "-").replace(" ", "-");
        filtered = [for (entry in catalog)
            if (query == "" || entry.folder.toLowerCase().replace("_", "-").replace(" ", "-").indexOf(query) >= 0) entry];
        selected = 0;
        first = 0;
        for (i in 0...filtered.length) if (filtered[i].folder == rememberedSong) { selected = i; break; }
        chooseDefaultDifficulty();
        showSelection();
    }

    function chooseDefaultDifficulty():Void {
        difficulty = 0;
        if (filtered.length == 0) return;
        var charts = filtered[selected].charts;
        for (i in 0...charts.length) if (charts[i].difficulty == "normal") difficulty = i;
        if (filtered[selected].folder == rememberedSong)
            for (i in 0...charts.length) if (charts[i].file == rememberedFile) difficulty = i;
    }

    function currentChart():ChartFile {
        if (filtered.length == 0) return null;
        return filtered[selected].charts[difficulty];
    }

    function chooseSong(index:Int):Void {
        if (loading || leaving || filtered.length == 0) return;
        index = Std.int(Math.max(0, Math.min(filtered.length - 1, index)));
        if (selected == index) return;
        selected = index;
        chooseDefaultDifficulty();
        showSelection();
        FlxG.sound.play(Paths.sound("scrollMenu"), 0.5);
    }

    function moveSong(delta:Int):Void {
        chooseSong(selected + delta);
    }

    function changeDifficulty(delta:Int):Void {
        if (loading || leaving || filtered.length == 0) return;
        var charts = filtered[selected].charts;
        if (charts.length < 2) return;
        difficulty = (difficulty + delta + charts.length) % charts.length;
        showSelection();
        FlxG.sound.play(Paths.sound("scrollMenu"), 0.5);
    }

    function displayName(id:String):String {
        return id.replace("_", " ").replace("-", " ");
    }

    function showSelection():Void {
        if (selected < first) first = selected;
        if (selected >= first + rows.length) first = selected - rows.length + 1;
        first = Std.int(Math.max(0, Math.min(first, filtered.length - rows.length)));
        listed.text = filtered.length + " songs";
        page.text = filtered.length == 0 ? "0 / 0" : (first + 1) + "-" + Std.int(Math.min(first + rows.length, filtered.length)) + " / " + filtered.length;
        for (i in 0...rows.length) {
            var row = rows[i];
            var index = first + i;
            var visible = index < filtered.length;
            row.bg.visible = row.name.visible = row.info.visible = visible;
            if (!visible) continue;
            var entry = filtered[index];
            var chosen = index == selected;
            row.bg.pixels.fillRect(row.bg.pixels.rect, chosen ? 0xFF24524F : Theme.SURFACE);
            row.bg.dirty = true;
            row.name.text = displayName(entry.folder);
            row.name.color = chosen ? Theme.ACCENT : Theme.TEXT;
            row.info.text = entry.charts.length + (entry.charts.length == 1 ? " chart" : " charts");
        }
        var chart = currentChart();
        selectedTitle.text = chart == null ? "No songs" : displayName(chart.folder);
        selectedDifficulty.text = chart == null ? "-" : chart.difficulty.toUpperCase();
        selectedFile.text = chart == null ? "-" : chart.folder + "/" + chart.file + ".json";
        selectedOrigin.text = chart == null ? "-" : chart.origin;
        diffLeft.active = diffRight.active = chart != null && filtered[selected].charts.length > 1;
        diffLeft.alpha = diffRight.alpha = diffLeft.active ? 1 : 0.45;
        openButton.active = chart != null && !loading;
        openButton.alpha = openButton.active ? 1 : 0.45;
        status.color = Theme.MUTED;
        status.text = chart == null ? (catalog.length == 0
            ? "No chart files found in assets/data/charts or enabled mods." : "No matching songs.") : "";
    }

    override function update(elapsed:Float):Void {
        if (leaving || system.StateTransition.isBusy()) return;
        if (loading) {
            if (FlxG.keys.justPressed.ESCAPE || controls.BACK) { requestBack(); return; }
            loadSeconds += elapsed;
            if (loadSeconds >= 25) finishError(requestID, "Loading timed out. Try opening the chart again.");
            // Keep Back clickable while an asynchronous sound request is in flight.
            super.update(elapsed);
            return;
        }

        if (search.text != filterText) {
            filterText = search.text;
            filterLibrary();
        }
        if (FlxG.keys.justPressed.ESCAPE || (!search.hasFocus && controls.BACK)) {
            if (search.hasFocus) search.hasFocus = false;
            else requestBack();
            return;
        }
        if (!search.hasFocus) {
            if (controls.UP_P) moveSong(-1);
            if (controls.DOWN_P) moveSong(1);
            if (controls.LEFT_P) changeDifficulty(-1);
            if (controls.RIGHT_P) changeDifficulty(1);
            if (FlxG.mouse.wheel != 0) moveSong(-FlxG.mouse.wheel);
            if (controls.ACCEPT) { openSelected(); return; }
        } else if (FlxG.keys.justPressed.ENTER) {
            search.hasFocus = false;
            return;
        }
        if (FlxG.mouse.justPressed) {
            var mouse = FlxG.mouse.getScreenPosition();
            for (i in 0...rows.length) {
                var row = rows[i];
                if (row.bg.visible && mouse.x >= row.bg.x && mouse.x < row.bg.x + row.bg.width
                    && mouse.y >= row.bg.y && mouse.y < row.bg.y + row.bg.height) {
                    search.hasFocus = false;
                    chooseSong(first + i);
                    break;
                }
            }
            mouse.put();
        }
        if (!leaving) super.update(elapsed);
    }

    function requestBack():Void {
        if (leaving) return;
        leaving = true;
        requestID++;
        search.hasFocus = false;
        system.StateTransition.switchTo(new EditorMenuState());
    }

    function finishError(id:Int, message:String):Void {
        if (leaving || requestID != id || !loading) return;
        requestID++;
        loading = false;
        search.active = true;
        openButton.label.text = "Open Chart";
        showSelection();
        status.color = Theme.DANGER;
        status.text = message;
        Logger.error("Chart picker: " + message);
    }

    function openSelected():Void {
        if (leaving || loading || system.StateTransition.isBusy()) return;
        var choice = currentChart();
        if (choice == null) return;
        Logger.info("Opening chart: " + choice.folder + "/" + choice.file + " (" + choice.difficulty + ")");
        search.hasFocus = false;
        loading = true;
        requestID++;
        var id = requestID;
        loadSeconds = 0;
        search.active = false;
        openButton.active = false;
        openButton.label.text = "Loading...";
        diffLeft.active = diffRight.active = false;
        status.color = Theme.ACCENT;
        status.text = "Preparing " + choice.file + ".json...";
        var song:SwagSong;
        try {
            song = ChartEditorDocument.loadFile(choice);
        } catch (e:Dynamic) {
            Logger.error("Chart JSON could not be loaded: " + e);
            finishError(id, "Invalid or missing chart JSON: " + choice.file);
            return;
        }

        ChartEditorDocument.prepareAudio(song, function() {
            if (leaving || requestID != id || !loading) return;
            prepareLibraries(choice, id, function() {
                if (leaving || requestID != id || !loading) return;
                Logger.success("Chart and audio prepared: " + choice.folder + "/" + choice.file);
                rememberedSong = choice.folder;
                rememberedFile = choice.file;
                PlayState.SONG = song;
                PlayState.isStoryMode = false;
                PlayState.storyDifficultyText = choice.difficulty.toUpperCase();
                PlayState.storyWeek = choice.week;
                Paths.setCurrentLevel(choice.week > 0 ? "week" + choice.week : "tutorial");
                ChartingEditorState.lastSection = 0;
                leaving = true;
                system.StateTransition.switchTo(new ChartingEditorState(false, null, choice, true));
            });
        }, function(message) finishError(id, message));
    }

    /** Games using NO_PRELOAD_ALL can reach the menu before shared/week assets are loaded. */
    function prepareLibraries(choice:ChartFile, id:Int, ready:Void->Void):Void {
        var libraries = ["shared", choice.week > 0 ? "week" + choice.week : "tutorial"];
        function next(index:Int):Void {
            if (leaving || requestID != id || !loading) return;
            if (index >= libraries.length) { ready(); return; }
            var name = libraries[index];
            try {
                @:privateAccess
                var available = lime.utils.Assets.libraryPaths.exists(name);
                if (lime.utils.Assets.getLibrary(name) != null || !available) {
                    next(index + 1);
                    return;
                }
                openfl.utils.Assets.loadLibrary(name).onComplete(function(_) next(index + 1))
                    .onError(function(_) finishError(id, "Could not load asset library: " + name));
            } catch (e:Dynamic) {
                finishError(id, "Could not load asset library: " + name);
            }
        }
        next(0);
    }
}
