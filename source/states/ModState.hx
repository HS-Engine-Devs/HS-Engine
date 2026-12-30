package states;

import flixel.FlxG;
import flixel.group.FlxGroup;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.addons.display.FlxBackdrop;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;
import system.ModSupport;
import system.ModSupport.ModMetadata;
import system.ModSupport.ModPaths;
import system.ModMenuRefresh;
import system.MenuRouter;

private typedef LibraryRow = {
    var edge:FlxSprite;
    var background:FlxSprite;
    var stripe:FlxSprite;
    var iconBack:FlxSprite;
    var icon:FlxSprite;
    var initials:FlxText;
    var name:FlxText;
    var meta:FlxText;
    var toggle:FlxSprite;
    var state:FlxText;
    var folder:String;
}

private typedef LibraryButton = {
    var edge:FlxSprite;
    var background:FlxSprite;
    var label:FlxText;
}

class ModState extends MusicBeatState {
    private static inline var BG:Int = 0xFF0B111B;
    private static inline var PANEL:Int = 0xFF131D2B;
    private static inline var SURFACE:Int = 0xFF1E2B3D;
    private static inline var BORDER:Int = 0xFF30445B;
    private static inline var TEXT:Int = 0xFFE7F1F8;
    private static inline var MUTED:Int = 0xFF98ACC2;
    private static inline var ACCENT:Int = 0xFF59DEC9;
    private static inline var WARM:Int = 0xFFE6B873;

    private var bg:FlxBackdrop;
    private var shade:FlxSprite;
    private var listPanel:FlxSprite;
    private var detailPanel:FlxSprite;
    private var listGroup:FlxGroup;
    private var rows:Array<LibraryRow> = [];
    private var mods:Array<ModMetadata> = [];
    private var selectedIndex:Int = -1;
    private var firstVisible:Int = 0;
    private var visibleRows:Int;
    private var hoverRow:Int = -1;

    private var heroBanner:FlxSprite;
    private var bannerShade:FlxSprite;
    private var detailIcon:FlxSprite;
    private var iconPlaceholder:FlxText;
    private var titleText:FlxText;
    private var authorText:FlxText;
    private var versionText:FlxText;
    private var sourceText:FlxText;
    private var statusText:FlxText;
    private var descriptionText:FlxText;
    private var descriptionPage:FlxText;
    private var countText:FlxText;
    private var emptyText:FlxText;
    private var scrollThumb:FlxSprite;
    private var scrollTrack:FlxSprite;
    private var restartText:FlxText;
    private var action:LibraryButton;
    private var refreshButton:LibraryButton;
    private var editorButton:LibraryButton;
    private var backButton:LibraryButton;

    private var margin:Int;
    private var panelY:Int;
    private var panelH:Int;
    private var listW:Int;
    private var detailX:Int;
    private var detailW:Int;
    private var rowH:Int;
    private var rowPitch:Int;
    private var iconSize:Int;
    private var heroW:Int;
    private var heroH:Int;
    private var descriptionY:Int;
    private var descriptionBottom:Int;
    private var descriptionSize:Int;
    private var descLines:Array<String> = [];
    private var descFirst:Int = 0;
    private var descVisible:Int = 1;
    private var detailFolder:String = null;
    private var iconCache:Map<String, FlxGraphic> = new Map();
    private var bannerCache:Map<String, FlxGraphic> = new Map();
    private var bannerOrder:Array<String> = [];
    private var detailTween:FlxTween;
    private var originalEnabled:Array<String> = [];
    private var originalRestart:Array<String> = [];
    private var refreshed:Bool = false;
    private var toggled:Bool = false;
    private var leaving:Bool = false;

    override function create():Void {
        FlxG.mouse.visible = true;
        #if desktop
        DiscordClient.changePresence("In the Mod Library", null);
        #end

        margin = Std.int(Math.max(18, Math.min(34, FlxG.width * 0.027)));
        panelY = 94;
        panelH = FlxG.height - panelY - 76;
        listW = Std.int((FlxG.width - margin * 2 - 18) * 0.37);
        detailX = margin + listW + 18;
        detailW = FlxG.width - detailX - margin;
        rowH = FlxG.height >= 680 ? 68 : 60;
        rowPitch = rowH + 8;
        iconSize = rowH - 20;
        visibleRows = Std.int(Math.max(1, Math.floor((panelH - 57) / rowPitch)));

        bg = new FlxBackdrop(Paths.image('menuDesat'));
        bg.color = 0xFF263B49;
        bg.velocity.set(-8, 0);
        add(bg);
        shade = rect(0, 0, FlxG.width, FlxG.height, BG);
        shade.alpha = 0.91;
        add(shade);

        add(rect(margin, 25, 4, 45, ACCENT));
        add(label(margin + 15, 23, FlxG.width * 0.55, "MOD LIBRARY", 34, TEXT));
        countText = label(FlxG.width - margin - 300, 37, 300, "", 17, ACCENT, "right");
        add(countText);
        add(rect(margin, 80, FlxG.width - margin * 2, 1, BORDER));

        listPanel = panel(margin, panelY, listW, panelH);
        detailPanel = panel(detailX, panelY, detailW, panelH);
        add(label(margin + 15, panelY + 13, listW - 30, "INSTALLED MODS", 18, TEXT));
        add(rect(margin + 12, panelY + 42, listW - 24, 1, BORDER));

        listGroup = new FlxGroup();
        add(listGroup);
        buildRows();
        emptyText = label(margin + 12, panelY + 72, listW - 24, "No mods installed", 18, MUTED, "center");
        add(emptyText);
        scrollTrack = rect(margin + listW - 8, panelY + 51, 3, visibleRows * rowPitch - 8, BORDER);
        scrollThumb = rect(scrollTrack.x, scrollTrack.y, 3, 10, ACCENT);
        add(scrollTrack);
        add(scrollThumb);

        createDetailsPanel();
        var footerY = FlxG.height - 54;
        backButton = button(margin, footerY, 120, 36, "ESC  BACK");
        refreshButton = button(margin + 132, footerY, 146, 36, "R  REFRESH");
        editorButton = button(margin + 290, footerY, 132, 36, "7  EDITOR");
        if (FlxG.width >= 1000)
            add(label(margin + 440, footerY + 7, FlxG.width - margin * 2 - 440,
                "UP/DOWN  SELECT  /  ENTER  TOGGLE", 14, MUTED, "right"));

        // Snapshot the active set before discovering newly installed mods.
        originalEnabled = ModPaths.enabledModNames();
        originalRestart = ModPaths.restartModNames();
        ModPaths.loadMods();
        reloadMods();
        super.create();
    }

    private function rect(x:Float, y:Float, w:Float, h:Float, tint:Int):FlxSprite {
        var sprite = new FlxSprite(x, y).makeGraphic(Std.int(Math.max(1, w)), Std.int(Math.max(1, h)), FlxColor.WHITE);
        sprite.color = tint;
        sprite.scrollFactor.set();
        return sprite;
    }

    private function label(x:Float, y:Float, w:Float, value:String, size:Int, tint:Int = TEXT, align:String = "left"):FlxText {
        var text = new FlxText(x, y, Math.max(1, w), value, size);
        text.setFormat(Paths.font("vcr.ttf"), size, tint, align);
        text.wordWrap = false;
        text.scrollFactor.set();
        return text;
    }

    private function panel(x:Int, y:Int, w:Int, h:Int):FlxSprite {
        var edge = rect(x, y, w, h, BORDER);
        add(edge);
        add(rect(x + 1, y + 1, w - 2, h - 2, PANEL));
        return edge;
    }

    private function button(x:Float, y:Float, w:Int, h:Int, value:String):LibraryButton {
        var edge = rect(x, y, w, h, BORDER);
        add(edge);
        var body = rect(x + 1, y + 1, w - 2, h - 2, SURFACE);
        var caption = label(x + 2, y + (h - 20) / 2, w - 4, value, 15, TEXT, "center");
        add(body);
        add(caption);
        return {edge:edge, background:body, label:caption};
    }

    private function fit(value:String, width:Float, size:Int):String {
        if (value == null) return "";
        value = StringTools.replace(StringTools.replace(value, "\r", ""), "\n", " ");
        var capacity = Std.int(Math.max(1, Math.floor((width - 6) / (size * 0.66))));
        if (value.length <= capacity) return value;
        return capacity > 3 ? value.substr(0, capacity - 3) + "..." : value.substr(0, capacity);
    }

    private function initials(name:String):String {
        var result = StringTools.trim(name).toUpperCase();
        return result.length == 0 ? "?" : result.substr(0, 2);
    }

    private function buildRows():Void {
        var x = margin + 12;
        var w = listW - 24;
        var toggleW = 52;
        var textX = x + iconSize + 21;
        var textW = x + w - toggleW - 14 - textX;
        for (i in 0...visibleRows) {
            var y = panelY + 51 + i * rowPitch;
            var iy = y + (rowH - iconSize) / 2;
            var tx = x + w - toggleW - 9;
            var row:LibraryRow = {
                edge:rect(x, y, w, rowH, BORDER),
                background:rect(x + 1, y + 1, w - 2, rowH - 2, SURFACE),
                stripe:rect(x + 1, y + 1, 3, rowH - 2, ACCENT),
                iconBack:rect(x + 9, iy, iconSize, iconSize, 0xFF263B4C),
                icon:rect(x + 9, iy, iconSize, iconSize, FlxColor.WHITE),
                initials:label(x + 9, iy + (iconSize - 22) / 2, iconSize, "", 18, ACCENT, "center"),
                name:label(textX, y + 9, textW, "", 17, TEXT),
                meta:label(textX, y + rowH - 27, textW, "", 12, MUTED),
                toggle:rect(tx, y + (rowH - 28) / 2, toggleW, 28, BORDER),
                state:label(tx, y + (rowH - 19) / 2, toggleW, "", 15, MUTED, "center"),
                folder:null
            };
            for (sprite in rowSprites(row)) listGroup.add(sprite);
            rows.push(row);
        }
    }

    private function rowSprites(row:LibraryRow):Array<FlxSprite> {
        return [row.edge, row.background, row.stripe, row.iconBack, row.icon, row.initials,
            row.name, row.meta, row.toggle, row.state];
    }

    private function createDetailsPanel():Void {
        var x = detailX + 12;
        var y = panelY + 12;
        heroW = detailW - 24;
        heroH = Std.int(Math.max(102, Math.min(174, panelH * 0.32)));
        // A quiet gradient built in code, used when a mod has no banner.
        var bitmap = new BitmapData(heroW, heroH, false, 0xFF152536);
        for (line in 0...heroW) {
            var t = line / heroW;
            var r = Std.int(25 - 10 * t);
            var g = Std.int(61 - 28 * t);
            var b = Std.int(66 - 11 * t);
            bitmap.fillRect(new Rectangle(line, 0, 1, heroH), 0xFF000000 | (r << 16) | (g << 8) | b);
        }
        var hero = new FlxSprite(x, y).loadGraphic(bitmap);
        hero.scrollFactor.set();
        add(hero);
        heroBanner = rect(x, y, heroW, heroH, FlxColor.WHITE);
        add(heroBanner);
        bannerShade = rect(x, y, heroW, heroH, BG);
        bannerShade.alpha = 0.57;
        add(bannerShade);
        add(rect(x, y + heroH - 2, heroW, 2, ACCENT));

        var size = Std.int(Math.min(132, heroH - 26));
        var iconX = x + 14;
        var iconY = y + (heroH - size) / 2;
        add(rect(iconX - 2, iconY - 2, size + 4, size + 4, BORDER));
        add(rect(iconX, iconY, size, size, 0xFF203746));
        detailIcon = rect(iconX, iconY, size, size, FlxColor.WHITE);
        add(detailIcon);
        iconPlaceholder = label(iconX, iconY + (size - 34) / 2, size, "", 28, ACCENT, "center");
        add(iconPlaceholder);

        var textX = iconX + size + 17;
        var textW = x + heroW - textX - 12;
        var titleSize = detailW >= 600 ? 28 : 23;
        titleText = label(textX, y + heroH / 2 - 32, textW, "", titleSize, TEXT);
        authorText = label(textX, y + heroH / 2 + 5, textW, "", 16, ACCENT);
        add(titleText);
        add(authorText);

        var metaY = y + heroH + 12;
        var cell = Std.int(heroW / 3);
        add(rect(x, metaY, heroW, 55, BG));
        versionText = metaCell(x, metaY, cell, "VERSION");
        sourceText = metaCell(x + cell, metaY, cell, "FORMAT");
        statusText = metaCell(x + cell * 2, metaY, heroW - cell * 2, "STATUS");
        add(rect(x + cell, metaY + 10, 1, 35, BORDER));
        add(rect(x + cell * 2, metaY + 10, 1, 35, BORDER));

        var headingY = metaY + 67;
        add(label(x + 3, headingY, heroW - 6, "DESCRIPTION", 16, ACCENT));
        descriptionPage = label(x + heroW - 105, headingY + 2, 103, "", 12, MUTED, "right");
        add(descriptionPage);
        descriptionY = headingY + 26;
        var actionY = panelY + panelH - 53;
        descriptionBottom = actionY - 12;
        descriptionSize = FlxG.height < 630 ? 15 : 17;
        descVisible = Std.int(Math.max(1, Math.floor((descriptionBottom - descriptionY - 5) / (descriptionSize * 1.35))));
        descriptionText = label(x + 3, descriptionY, heroW - 6, "", descriptionSize, TEXT);
        add(descriptionText);

        add(rect(x, actionY - 2, heroW, 1, BORDER));
        var actionWidth = Std.int(Math.min(206, heroW * 0.52));
        action = button(x, actionY + 9, actionWidth, 32, "ENABLE MOD");
        restartText = label(x + actionWidth + 8, actionY + 6, heroW - actionWidth - 8, "", 13, WARM, "right");
        add(restartText);
    }

    private function metaCell(x:Int, y:Int, w:Int, name:String):FlxText {
        add(label(x + 10, y + 6, w - 20, name, 12, MUTED));
        var value = label(x + 10, y + 25, w - 20, "", 17, TEXT);
        add(value);
        return value;
    }

    /** Decode once, scale without stretching, and let Flixel own the cached graphic. */
    private function loadArtwork(path:String, w:Int, h:Int, cover:Bool):FlxGraphic {
        if (path == null || !ModPaths.exists(path)) return null;
        var source:BitmapData = null;
        var scaled:BitmapData = null;
        try {
            source = BitmapData.fromBytes(ModPaths.readBytes(path));
            if (source == null || source.width <= 0 || source.height <= 0) throw "Invalid image";
            var ratio:Float = cover ? Math.max(w / source.width, h / source.height) : Math.min(w / source.width, h / source.height);
            var matrix = new Matrix();
            matrix.scale(ratio, ratio);
            matrix.translate((w - source.width * ratio) / 2, (h - source.height * ratio) / 2);
            scaled = new BitmapData(w, h, true, 0);
            scaled.draw(source, matrix, null, null, null, true);
            source.dispose();
            source = null;
            var graphic = FlxGraphic.fromBitmapData(scaled);
            graphic.persist = true;
            return graphic;
        } catch (error:Dynamic) {
            if (source != null) source.dispose();
            if (scaled != null) scaled.dispose();
            Logger.log("Warn: could not load mod artwork " + path + ": " + error);
            return null;
        }
    }

    private function getIcon(mod:ModMetadata):FlxGraphic {
        if (!iconCache.exists(mod.folder))
            iconCache.set(mod.folder, loadArtwork(mod.iconPath, 144, 144, false));
        return iconCache.get(mod.folder);
    }

    private function getBanner(mod:ModMetadata):FlxGraphic {
        if (!bannerCache.exists(mod.folder)) {
            var graphic = loadArtwork(ModPaths.modPath(mod.folder, "banner.png"), heroW, heroH, true);
            bannerCache.set(mod.folder, graphic);
            bannerOrder.push(mod.folder);
            // Bound the memory used by large preview images.
            if (bannerOrder.length > 4) {
                var old = bannerOrder.shift();
                releaseGraphic(bannerCache.get(old));
                bannerCache.remove(old);
            }
        }
        return bannerCache.get(mod.folder);
    }

    private function releaseGraphic(graphic:FlxGraphic):Void {
        if (graphic != null) {
            graphic.persist = false;
            graphic.destroyOnNoUse = true;
        }
    }

    private function clearArtwork():Void {
        for (graphic in iconCache) releaseGraphic(graphic);
        for (graphic in bannerCache) releaseGraphic(graphic);
        iconCache = new Map();
        bannerCache = new Map();
        bannerOrder = [];
        for (row in rows) row.folder = null;
        detailFolder = null;
    }

    private function showIcon(sprite:FlxSprite, placeholder:FlxText, mod:ModMetadata, size:Int):Void {
        var graphic = getIcon(mod);
        sprite.visible = graphic != null;
        placeholder.visible = graphic == null;
        if (graphic != null) {
            sprite.loadGraphic(graphic);
            sprite.setGraphicSize(size, size);
            sprite.updateHitbox();
        } else {
            placeholder.text = initials(mod.name);
        }
    }

    private function reloadMods():Void {
        var oldFolder = selectedIndex >= 0 && selectedIndex < mods.length ? mods[selectedIndex].folder : null;
        clearArtwork();
        mods = [for (modFolder in ModPaths.getModFolders()) ModSupport.getModMetadata(modFolder.folder)];
        var enabledCount = [for (mod in mods) if (mod.enabled) mod].length;
        Logger.info("Mod catalog: " + enabledCount + " enabled / " + mods.length + " installed");
        selectedIndex = mods.length > 0 ? Std.int(Math.max(0, Math.min(selectedIndex, mods.length - 1))) : -1;
        if (oldFolder != null)
            for (i in 0...mods.length) if (mods[i].folder == oldFolder) { selectedIndex = i; break; }
        updateSelection(false);
    }

    private function updateCount():Void {
        var enabled = 0;
        for (mod in mods) if (mod.enabled) enabled++;
        countText.text = enabled + " ENABLED  /  " + mods.length + " INSTALLED";
    }

    private function updateListLayout():Void {
        var maxFirst = Std.int(Math.max(0, mods.length - visibleRows));
        firstVisible = Std.int(Math.max(0, Math.min(firstVisible, maxFirst)));
        emptyText.visible = mods.length == 0;
        for (i in 0...rows.length) {
            var row = rows[i];
            var index = firstVisible + i;
            if (index >= mods.length) {
                for (sprite in rowSprites(row)) sprite.visible = false;
                row.folder = null;
                continue;
            }

            var mod = mods[index];
            var selected = index == selectedIndex;
            row.edge.visible = row.background.visible = row.iconBack.visible = row.name.visible = row.meta.visible = row.toggle.visible = row.state.visible = true;
            row.stripe.visible = selected;
            if (row.folder != mod.folder) {
                row.folder = mod.folder;
                row.name.text = fit(mod.name, row.name.fieldWidth, 17);
                row.meta.text = fit((mod.isZip ? "ZIP" : "FOLDER") + "  /  v" + mod.version, row.meta.fieldWidth, 12);
                showIcon(row.icon, row.initials, mod, iconSize);
            }
            row.edge.color = selected ? ACCENT : (i == hoverRow ? 0xFF50718A : BORDER);
            row.background.color = selected ? 0xFF24424B : (i == hoverRow ? 0xFF273B4E : SURFACE);
            row.toggle.color = mod.enabled ? 0xFF174B47 : 0xFF343E50;
            row.state.color = mod.enabled ? ACCENT : MUTED;
            var state = mod.enabled ? "ON" : "OFF";
            if (row.state.text != state) row.state.text = state;
        }

        scrollTrack.visible = scrollThumb.visible = maxFirst > 0;
        if (maxFirst > 0) {
            var trackH = visibleRows * rowPitch - 8;
            var thumbH = Std.int(Math.max(18, trackH * visibleRows / mods.length));
            scrollThumb.setGraphicSize(3, thumbH);
            scrollThumb.updateHitbox();
            scrollThumb.x = scrollTrack.x;
            scrollThumb.y = scrollTrack.y + (trackH - thumbH) * firstVisible / maxFirst;
        }
    }

    private function setDescription(value:String):Void {
        descLines = [];
        descFirst = 0;
        var capacity = Std.int(Math.max(8, Math.floor((descriptionText.fieldWidth - 8) / (descriptionSize * 0.66))));
        for (paragraph in StringTools.replace(value == null ? "" : value, "\r", "").split("\n")) {
            var line = "";
            for (token in paragraph.split(" ")) {
                var word = token;
                if (word.length == 0) continue;
                if (line.length > 0 && line.length + 1 + word.length > capacity) {
                    descLines.push(line);
                    line = "";
                }
                while (word.length > capacity) {
                    descLines.push(word.substr(0, capacity));
                    word = word.substr(capacity);
                }
                if (word.length > 0) line += (line.length > 0 ? " " : "") + word;
            }
            if (line.length > 0 || paragraph.length == 0) descLines.push(line);
        }
        if (descLines.length == 0) descLines.push("No description provided.");
        updateDescription();
    }

    private function updateDescription():Void {
        descFirst = Std.int(Math.max(0, Math.min(descFirst, descLines.length - descVisible)));
        var end = Std.int(Math.min(descLines.length, descFirst + descVisible));
        descriptionText.text = descLines.slice(descFirst, end).join("\n");
        descriptionPage.text = descLines.length > descVisible ? (descFirst + 1) + "-" + end + "/" + descLines.length : "";
    }

    private function updateSelection(animate:Bool = true):Void {
        updateCount();
        var valid = selectedIndex >= 0 && selectedIndex < mods.length;
        action.edge.visible = action.background.visible = action.label.visible = valid;
        if (!valid) {
            if (detailTween != null) detailTween.cancel();
            titleText.alpha = 1;
            titleText.text = fit("No mods installed", titleText.fieldWidth, titleText.size);
            authorText.text = fit("Add mods to mods/", authorText.fieldWidth, 16);
            detailIcon.visible = heroBanner.visible = bannerShade.visible = false;
            detailFolder = null;
            iconPlaceholder.visible = true;
            iconPlaceholder.text = "--";
            versionText.text = sourceText.text = statusText.text = "--";
            statusText.color = MUTED;
            restartText.text = "";
            setDescription("Put a mod folder or ZIP archive in mods/ and press R to refresh. You can include mod.json, icon.png and an optional banner.png in its root.");
            updateListLayout();
            return;
        }

        var mod = mods[selectedIndex];
        if (detailFolder != mod.folder) {
            detailFolder = mod.folder;
            titleText.text = fit(mod.name, titleText.fieldWidth, titleText.size);
            authorText.text = fit("by " + mod.author, authorText.fieldWidth, 16);
            showIcon(detailIcon, iconPlaceholder, mod, Std.int(Math.min(132, heroH - 26)));
            var banner = getBanner(mod);
            heroBanner.visible = bannerShade.visible = banner != null;
            if (banner != null) heroBanner.loadGraphic(banner);
            setDescription(mod.description);
            if (detailTween != null) detailTween.cancel();
            titleText.alpha = animate ? 0.55 : 1;
            if (animate) detailTween = FlxTween.tween(titleText, {alpha: 1}, 0.15);
        }

        versionText.text = fit("v" + mod.version, versionText.fieldWidth, 17);
        sourceText.text = mod.isZip ? "ZIP" : "FOLDER";
        statusText.text = fit(mod.enabled ? "ENABLED" : "DISABLED", statusText.fieldWidth, 17);
        statusText.color = mod.enabled ? ACCENT : WARM;
        action.label.text = mod.enabled ? "DISABLE MOD" : "ENABLE MOD";
        restartText.text = ModPaths.modRequiresRestart(mod.folder) ? "RESTART ON CHANGE" : "";
        // Keep the restart flag readable in the compact layout.
        if (restartText.text != "" && restartText.fieldWidth < 150) restartText.text = "RESTART";
        if (selectedIndex < firstVisible) firstVisible = selectedIndex;
        if (selectedIndex >= firstVisible + visibleRows) firstVisible = selectedIndex - visibleRows + 1;
        updateListLayout();
        updateButtonColors();
    }

    private function updateButtonColors():Void {
        for (item in [backButton, refreshButton, editorButton]) {
            if (item != null) item.background.color = FlxG.mouse.overlaps(item.background) ? 0xFF314A5E : SURFACE;
        }
        if (action.background.visible && selectedIndex >= 0 && selectedIndex < mods.length) {
            var mouseOver = FlxG.mouse.overlaps(action.background);
            var enabled = mods[selectedIndex].enabled;
            action.background.color = enabled ? (mouseOver ? 0xFF69503A : 0xFF47382E) : (mouseOver ? 0xFF237F73 : 0xFF19574F);
            action.label.color = enabled ? WARM : ACCENT;
        }
    }

    override function update(elapsed:Float):Void {
        if (leaving) return;
        super.update(elapsed);
        if (!system.StateTransition.isBusy()) handleInput();
    }

    private function handleInput():Void {
        var mouseRow = -1;
        for (i in 0...rows.length) {
            if (rows[i].edge.visible && FlxG.mouse.overlaps(rows[i].edge)) { mouseRow = i; break; }
        }
        if (hoverRow != mouseRow) {
            hoverRow = mouseRow;
            updateListLayout();
        }
        updateButtonColors();
        if (FlxG.mouse.wheel != 0) {
            if (FlxG.mouse.overlaps(listPanel)) {
                firstVisible -= FlxG.mouse.wheel;
                updateListLayout();
            } else if (FlxG.mouse.overlaps(detailPanel) && FlxG.mouse.y >= descriptionY - 26
                && FlxG.mouse.y < descriptionBottom) {
                descFirst -= FlxG.mouse.wheel * 2;
                updateDescription();
            }
        }

        if (FlxG.mouse.justPressed) {
            if (FlxG.mouse.overlaps(backButton.background)) { exitLibrary(); return; }
            if (FlxG.mouse.overlaps(refreshButton.background)) { refreshLibrary(); return; }
            if (FlxG.mouse.overlaps(editorButton.background)) { openEditor(); return; }
            if (action.background.visible && FlxG.mouse.overlaps(action.background)) { toggleSelectedMod(); return; }
            if (mouseRow >= 0 && rows[mouseRow].edge.visible && firstVisible + mouseRow < mods.length) {
                var index = firstVisible + mouseRow;
                if (index != selectedIndex) {
                    selectedIndex = index;
                    FlxG.sound.play(Paths.sound('scrollMenu'));
                    updateSelection();
                }
                if (FlxG.mouse.overlaps(rows[mouseRow].toggle)) toggleSelectedMod();
                return;
            }
        }

        if (controls.UP_P || controls.DOWN_P) {
            if (mods.length == 0) return;
            selectedIndex = (selectedIndex + (controls.UP_P ? -1 : 1) + mods.length) % mods.length;
            FlxG.sound.play(Paths.sound('scrollMenu'));
            updateSelection();
        } else if (FlxG.keys.justPressed.SEVEN) {
            openEditor();
        } else if (FlxG.keys.justPressed.R) {
            refreshLibrary();
        } else if (controls.BACK) {
            exitLibrary();
        } else if (controls.ACCEPT) {
            toggleSelectedMod();
        }
    }

    private function openEditor():Void {
        leaving = true;
        FlxG.mouse.visible = false;
        system.StateTransition.switchTo(new states.editors.EditorMenuState());
    }

    private function refreshLibrary():Void {
        Logger.info("Refreshing installed mods");
        ModPaths.loadMods();
        refreshed = true;
        scriptState.disposePython();
        scriptState = new system.ModSupport.ModScripts();
        reloadMods();
        FlxG.sound.play(Paths.sound('scrollMenu'));
    }

    private function toggleSelectedMod():Void {
        if (selectedIndex < 0 || selectedIndex >= mods.length) return;
        var selectedMod = mods[selectedIndex];
        ModPaths.toggleMod(selectedMod.folder, !selectedMod.enabled);
        selectedMod.enabled = ModPaths.isModEnabled(selectedMod.folder);
        Logger.info("Mod " + selectedMod.folder + " is now " + (selectedMod.enabled ? "enabled" : "disabled"));
        toggled = true;
        // Existing hooks came from the previous active mod set.
        scriptState.disposePython();
        scriptState = new system.ModSupport.ModScripts();
        updateSelection(false);
    }

    override public function destroy():Void {
        if (detailTween != null) detailTween.cancel();
        clearArtwork();
        super.destroy();
    }

    private function exitLibrary():Void {
        if (leaving) return;
        leaving = true;
        FlxG.mouse.visible = false;
        var currentEnabled = ModPaths.enabledModNames();
        var currentRestart = ModPaths.restartModNames();
        var changed = ModMenuRefresh.changed(originalEnabled, currentEnabled);
        var restart = ModMenuRefresh.requiresRestart(originalEnabled, currentEnabled,
            originalRestart, currentRestart, refreshed);
        Logger.info("Leaving mod library: changed=" + changed + ", refreshed=" + refreshed + ", restart=" + restart);

        if (changed || refreshed) {
            Paths.invalidateModAssets();
            try {
                Config.loadCustomOptions();
            } catch (error:Dynamic) {
                Logger.log("Error: refreshing mod options: " + error);
            }
        }

        if (restart) {
            Logger.info("Performing soft restart to apply mod configuration");
            // A soft restart re-enters TitleState exactly once. Flixel releases the
            // old state normally; it does not reset the application or Discord.
            if (FlxG.sound.music != null) FlxG.sound.music.stop();
            Conductor.songPosition = 0;
            TitleState.initialized = false;
            TitleState.closedState = false;
            // For a mod menu, reinitialize in a hidden TitleState and reveal only
            // the final destination. A true vanilla restart still shows its title.
            if ((ModPaths.script("data/states/TitleState") != null || system.python.PythonPaths.find("states/TitleState.py") != null))
                system.StateTransition.switchTo(new TitleState(true, true));
            else
                system.StateTransition.switchTo(new TitleState());
            return;
        }

        // Never consult the stale ModState interpreter after a toggle/refresh.
        // TitleState is the canonical fresh hook; also support mods which only
        // supply a local ModState.goToMenu (without replaying their create hook).
        if (changed || refreshed || toggled) {
            if ((ModPaths.script("data/states/TitleState") != null || system.python.PythonPaths.find("states/TitleState.py") != null)) {
                MenuRouter.open();
                return;
            }
            loadStateScripts(true);
        }
        MenuRouter.open(this);
    }

}
