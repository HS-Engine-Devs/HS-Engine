package states;

import flixel.FlxG;
import flixel.input.keyboard.FlxKey;
import substates.KeyBindMenu;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.group.FlxGroup.FlxTypedGroup;
import system.OptionKeyRepeat;
import system.OptionNumberMath;
import system.FrameSync;
import game.OptionValueAlphabet;

using StringTools;

class OptionsState extends MusicBeatState {
	var options:Array<String> = ['Preferences', 'Controls', 'Exit'];

	private static var curSelected:Int = 0;
	private var grpOptions:FlxTypedGroup<Alphabet>;

    // Keep the expensive Controls UI for this OptionsState only; Preferences
    // and all other states retain their ordinary destruction behavior.
    private var controlsMenu:KeyBindMenu;
    private var waitForMenuRelease:Bool = false;

    override function create() {
        persistentUpdate = false;
        destroySubStates = true;
		#if desktop
		DiscordClient.changePresence("In the Options Menu", null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFFea71fd;
		add(bg);

		grpOptions = new FlxTypedGroup<Alphabet>();
		add(grpOptions);

		for (i in 0...options.length) {
            var optionText:Alphabet = new Alphabet(0, 0, options[i], true);
            optionText.screenCenter();
            optionText.y += (100 * (i - (options.length / 2))) + 50;
            grpOptions.add(optionText);
        }

		changeSelection();
		Config.save();
		super.create();
	}

    override function closeSubState() {
        var closing = subState;
        var isControls = controlsMenu != null && closing == controlsMenu;
        if (isControls) destroySubStates = false;
        super.closeSubState();
        if (closing == null) return;

        // The same BACKSPACE/ESCAPE press must not leave Options as well.
        waitForMenuRelease = true;
        if (isControls) {
            // KeyBindMenu has already saved changed bindings. Avoid another
            // synchronous disk flush and retain its graphics for reopening.
            Logger.info("Controls menu closed (preview retained)");
        } else {
            Config.save();
            Logger.info("Preferences saved after closing options panel");
        }
    }

    override function update(elapsed:Float) {
        if (system.StateTransition.isBusy() || subState != null) {
            super.update(elapsed);
            return;
        }
        if (waitForMenuRelease) {
            if (!FlxG.keys.anyPressed([FlxKey.ENTER, FlxKey.SPACE, FlxKey.Z,
                FlxKey.BACKSPACE, FlxKey.ESCAPE])) waitForMenuRelease = false;
            super.update(elapsed);
            return;
        }
        if (controls.UP_P)
            changeSelection(-1);
        if (controls.DOWN_P)
            changeSelection(1);
        if (controls.ACCEPT) {
            var selected = options[curSelected];
            openSelectedOption(selected);
            if (selected != 'Exit') super.update(elapsed);
            return;
        }
        if (controls.BACK) {
            system.MenuRouter.open(this);
            return;
        }
        super.update(elapsed);
    }

    function openSelectedOption(label:String) {
        if (subState != null) return;
        Logger.info("Options action: " + label);
        switch(label) {
            case 'Preferences':
                destroySubStates = true;
                openSubState(new PreferencesSubstate());
            case 'Controls':
                if (controlsMenu == null) controlsMenu = new KeyBindMenu();
                controlsMenu.prepareOpen();
                // Flixel's closeSubState keeps this instance alive. Leave the
                // flag false until opening a different panel or destroying us.
                destroySubStates = false;
                openSubState(controlsMenu);
            case 'Exit':
                system.MenuRouter.open(this);
        }
    }

    override public function destroy():Void {
        var cached = controlsMenu;
        controlsMenu = null;
        destroySubStates = true;
        // Flixel owns the currently open substate; we own the closed cache.
        if (cached != null && subState != cached) cached.destroy();
        super.destroy();
    }

	function changeSelection(change:Int = 0) {
		curSelected += change;
		if (curSelected < 0)
			curSelected = options.length - 1;
		if (curSelected >= options.length)
			curSelected = 0;
		var bullShit:Int = 0;
		for (item in grpOptions.members) {
			item.targetY = bullShit - curSelected;
			bullShit++;
			item.alpha = 0.6;
			if (item.targetY == 0) {
				item.alpha = 1;
			}
		}
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}
}

class PreferencesSubstate extends MusicBeatSubstate
{
	private static var curSelected:Int = 0;

	private var grpOptions:FlxTypedGroup<Alphabet>;
	private var checkboxArray:Array<CheckboxThingie> = [];
	private var checkboxNumber:Array<Int> = [];
	// Names and values both use Alphabet; changing a value reuses pooled glyphs.
	private var valueTexts:Array<OptionValueAlphabet> = [];
	private var keyRepeat:OptionKeyRepeat = new OptionKeyRepeat();
	private var suppressHorizontal:Bool = false;
	private var pendingCustomNames:Array<String> = [];
	private var pendingFrameRate:Bool = false;
	private var frameRateDelay:Float = 0;
	private var descText:FlxText;
	private var bg:FlxSprite;

	public static var baseOptions:Array<Option> = [
		{ name: 'GAMEPLAY', value: false, isUnselectable: true },
		{ name: 'Scroll Layout', value: 'Up', isUnselectable: false, type: OptionType.STRING, values: ['Up', 'Down', 'Middle', 'Down + Middle'] },
		{ name: 'BotPlay', value: false, isUnselectable: false },
		{ name: 'Ghost Tapping', value: false, isUnselectable: false },
		{ name: 'VISUALS', value: false, isUnselectable: true },
		{ name: 'Note Splashes', value: false, isUnselectable: false },
		{ name: 'Flashing Menu', value: false, isUnselectable: false },
		{ name: 'Camera Zooms', value: false, isUnselectable: false },
		#if !mobile
		{ name: 'FPS', value: false, isUnselectable: true },
		{ name: 'FPS Counter', value: false, isUnselectable: false },
		#if (windows && cpp)
		{ name: 'VSync', value: false, isUnselectable: false, type: OptionType.BOOL },
		#end
		{ name: 'FPS Cap', value: 60, isUnselectable: false, type: OptionType.INT, min: 30, max: 240, step: 1 },
		#end
		#if sys
		{ name: 'MODS', value: false, isUnselectable: true },
		{ name: 'Automatically Enable New Mods', value: true, isUnselectable: false },
		#if desktop
		{ name: 'Python Mod Scripts', value: false, isUnselectable: false, type: OptionType.BOOL },
		#end
		#end
	];

	static var options:Array<Option> = [];

	public function new()
	{
		super();

	    bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFFea71fd;
		add(bg);

		grpOptions = new FlxTypedGroup<Alphabet>();
		add(grpOptions);

		buildOptions();

		var valueAtlas = Paths.getSparrowAtlas('alphabet');
		var valueGlyphs = OptionValueAlphabet.buildGlyphMap(valueAtlas);
		for (i in 0...options.length)
		{
			var isCentered:Bool = options[i].isUnselectable;
			var optionLabel:String = options[i].name.split('_').join('-');
			if (!isCentered && hasValueText(options[i])) optionLabel += ':';

			var optionText:Alphabet = new Alphabet(0, 70 * i, optionLabel, false, false);
			optionText.isMenuItem = true;

			if (isCentered)
			{
				optionText.screenCenter(X);
				optionText.forceX = optionText.x;
			}
			else
			{
				var xOffset:Float = 300;
				if (options[i].type == OptionType.INT || options[i].type == OptionType.FLOAT || options[i].type == OptionType.STRING)
				{
					xOffset = 180;
				}
				optionText.x += xOffset;
				optionText.forceX = xOffset;
			}

			optionText.yMult = 90;
			optionText.targetY = i;
			grpOptions.add(optionText);

			var valueText:OptionValueAlphabet = null;
			if (!isCentered && hasValueText(options[i])) {
				// Limit very long names, but put the value directly after the final glyph.
				var nameWidth = FlxG.width * 0.64 - optionText.x - VALUE_GAP;
				var labelWidth = optionValueX(optionText) - optionText.x - VALUE_GAP;
				if (nameWidth > 0 && labelWidth > nameWidth) {
					var ratio = nameWidth / labelWidth;
					for (letter in optionText.lettersArray) {
						var localX = letter.x - optionText.x;
						var localY = letter.y - optionText.y;
						letter.scale.set(letter.scale.x * ratio, letter.scale.y * ratio);
						letter.updateHitbox();
						letter.setPosition(optionText.x + localX * ratio, optionText.y + localY * ratio);
					}
				}
				var valueX = optionValueX(optionText);
				var label = getValueText(options[i]);
				var reserve:Int = options[i].type == OptionType.FLOAT ? 24 : 14;
				if (options[i].type == OptionType.STRING && options[i].values != null) {
					for (choice in options[i].values)
						reserve = Std.int(Math.max(reserve, choice.length + 4));
				}
				reserve = Std.int(Math.max(reserve, label.length));
				valueText = new OptionValueAlphabet(valueAtlas, valueGlyphs,
					label, reserve, Math.max(1, FlxG.width - valueX - 40));
				valueText.scrollFactor.set();
				add(valueText);
			}
			valueTexts.push(valueText);

			if (!isCentered && (options[i].type == null || options[i].type == OptionType.BOOL))
			{
				var useCheckbox:Bool = true;
				if (useCheckbox)
				{
					var checkbox:CheckboxThingie = new CheckboxThingie(optionText.x - 105, optionText.y, Config.getBool(options[i].name));
					checkbox.sprTracker = optionText;
					checkboxArray.push(checkbox);
					checkboxNumber.push(i);
					add(checkbox);
				}
			}
		}

		descText = new FlxText(50, 600, 1180, "", 32);
		descText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		descText.scrollFactor.set();
		descText.borderSize = 2.4;
		add(descText);

		for (i in 0...options.length)
		{
			if (!options[i].isUnselectable)
			{
				curSelected = i;
				break;
			}
		}

		changeSelection();
		reloadValues();
	}

    function buildOptions():Void {
        options = baseOptions.copy();

        #if sys
        var activeMods = [ for (modFolder in ModPaths.getModFolders()) if (modFolder.enabled) modFolder.folder ];

        for (mods in activeMods) {
			var folder = ModPaths.modPath(mods, 'data/options');
			if (!ModPaths.isDirectory(folder)) continue;

			var files = ModPaths.readDirectory(folder);
            var jsonFiles = [ for (f in files) if (StringTools.endsWith(f, '.json')) f ];

            for (i in (options.length - 1)...0) {
                var opt = options[i];
                if (opt.modSource != mods) continue;

                var base = opt.name + '.json';
                if (jsonFiles.indexOf(base, 0) == -1) {
                    options.splice(i, 1);
                }
            }

            for (f in jsonFiles) {
                var name = f.substr(0, f.length - 5);
                var existsOpt = false;
                for (opt in options) {
                    if (opt.modSource == mods && opt.name == name) {
                        existsOpt = true;
                        break;
                    }
                }
                if (!existsOpt) {
					var jsonPath = ModPaths.modPath(mods, 'data/options/' + f);
					var content = ModPaths.readContent(jsonPath);
                    var parsed = haxe.Json.parse(content);
                    for (item in (cast parsed : OptionsData).options) {
                        var syncedOption:Option = Config.syncCustomOption({
                            name: item.name,
                            value: item.value,
                            isUnselectable: item.isUnselectable,
                            modSource: mods,
                            type: item.type == null ? OptionType.BOOL : item.type,
                            values: item.values,
                            min: item.min,
                            max: item.max,
                            step: item.step,
                            description: item.description
                        });
                        options.push({
                            name: syncedOption.name,
                            value: syncedOption.value,
                            isUnselectable: syncedOption.isUnselectable,
                            modSource: syncedOption.modSource,
                            type: syncedOption.type == null ? OptionType.BOOL : syncedOption.type,
                            values: syncedOption.values,
                            min: syncedOption.min,
                            max: syncedOption.max,
                            step: syncedOption.step,
                            description: syncedOption.description
                        });
                    }
                }
            }
        }
        #end
    }

	var nextAccept:Int = 5;
	function hasValueText(option:Option):Bool {
		return option.type == OptionType.INT || option.type == OptionType.FLOAT || option.type == OptionType.STRING;
	}

	function getValueText(option:Option):String {
		var value:String;
		if (option.type == OptionType.FLOAT) {
			var step = option.step == null ? 0.1 : option.step;
			var min = option.min == null ? 0.0 : option.min;
			var max = option.max == null ? 1.0 : option.max;
			value = Std.string(OptionNumberMath.rounded(Config.getFloat(option.name), step, min, max));
		} else {
			value = Std.string(Config.getOptionValue(option.name));
		}
		return "< " + value + " >";
	}

	function refreshSelectedValue():Void {
		var valueText = valueTexts[curSelected];
		if (valueText != null) {
			var label = getValueText(options[curSelected]);
			if (valueText.text != label) valueText.changeText(label);
		} else {
			for (i in 0...checkboxArray.length) {
				if (checkboxNumber[i] != curSelected) continue;
				var checkbox = checkboxArray[i];
				// The setter is idempotent and can repair a stale visual state.
				checkbox.daValue = Config.getBool(options[curSelected].name);
				break;
			}
		}
	}

	static inline var VALUE_GAP:Float = 20;

	// Alphabet places each character on its own baseline inside the sprite group.
	// Use the last real glyph rather than the group's bounding box or a screen column.
	function optionValueX(row:Alphabet):Float {
		if (row.lettersArray.length == 0) return row.x + VALUE_GAP;
		var last = row.lettersArray[row.lettersArray.length - 1];
		return last.x + last.width + VALUE_GAP;
	}

	function optionValueBaseline(row:Alphabet):Float {
		if (row.lettersArray.length == 0) return row.y + 90;
		var last = row.lettersArray[row.lettersArray.length - 1];
		return last.y + last.height;
	}

	function syncValuePositions():Void {
		for (i in 0...valueTexts.length) {
			var valueText = valueTexts[i];
			if (valueText == null) continue;
			var row = grpOptions.members[i];
			valueText.x = optionValueX(row);
			valueText.y = optionValueBaseline(row) - valueText.contentHeight;
		}
	}

	function flushPendingOptions():Void {
		if (pendingFrameRate) {
			pendingFrameRate = false;
			Config.applyFrameRate();
		}
		if (pendingCustomNames.length > 0) {
			Config.saveCustomOptions(pendingCustomNames);
			pendingCustomNames = [];
		}
	}

	function updateDescriptionText():Void {
		var daText:String = '';
		var selectedOption:Option = options[curSelected];
		switch(selectedOption.name) {
			case 'Scroll Layout':
				daText = "Choose up, down, middle, or middle-down note layout.";
			case 'Python Mod Scripts':
				daText = "Run Python from enabled mods. Only enable for trusted mods. New states/songs only.";
			case 'Automatically Enable New Mods':
				daText = "Automatically enable mods the first time they are detected.";
			case 'FPS Counter':
				daText = "Show the FPS counter on screen.";
			case 'VSync':
				daText = FrameSync.description();
			case 'FPS Cap':
				daText = FrameSync.active
					? "Manual cap saved for when VSync is OFF."
					: "Frame limit. Hold LEFT / RIGHT to adjust faster.";
			case 'BotPlay':
				daText = "Automatically plays for you.";
			case 'MiddleScroll':
				daText = "Center the notes on the screen.";
			case 'Ghost Tapping':
				daText = "Allows tapping outside the notes.";
			case 'Flashing Menu':
				daText = "Menu animations may flash.";
			case 'Note Splashes':
				daText = "Visual burst effects when hitting notes.";
			case 'Camera Zooms':
				daText = "Camera pulses with the beat.";
			default:
				if (selectedOption.description != null && selectedOption.description.length > 0) {
					daText = selectedOption.description;
				} else {
					daText = "";
				}
		}
		if (descText.text != daText) descText.text = daText;
	}

	function applyOptionValue(selectedOption:Option, direction:Int = 1, count:Int = 1, wrap:Bool = true):Void {
		var selectedName:String = selectedOption.name;
		var selectedType:OptionType = selectedOption.type == null ? OptionType.BOOL : selectedOption.type;
		var currentValue:Dynamic = Config.getOptionValue(selectedName);
		var nextValue:Dynamic = currentValue;

		switch(selectedType) {
			case OptionType.BOOL:
				nextValue = !cast(currentValue, Bool);
			case OptionType.INT:
				var current:Int = Config.getInt(selectedName);
				var minValue:Int = selectedOption.min != null ? Std.int(selectedOption.min) : 0;
				var maxValue:Int = selectedOption.max != null ? Std.int(selectedOption.max) : 100;
				var stepValue:Int = selectedOption.step != null ? Std.int(selectedOption.step) : 1;
				nextValue = Std.int(OptionNumberMath.advance(current, minValue, maxValue,
					stepValue, direction, count, wrap));
			case OptionType.FLOAT:
				var current:Float = Config.getFloat(selectedName);
				var stepValue:Float = selectedOption.step != null ? selectedOption.step : 0.1;
				var minValue:Float = selectedOption.min != null ? selectedOption.min : 0;
				var maxValue:Float = selectedOption.max != null ? selectedOption.max : 1;
				nextValue = OptionNumberMath.advance(current, minValue, maxValue,
					stepValue, direction, count, wrap);
			case OptionType.STRING:
				if (selectedOption.values != null && selectedOption.values.length > 0) {
					var currentIndex:Int = selectedOption.values.indexOf(cast(currentValue, String));
					if (currentIndex == -1) currentIndex = 0;
					currentIndex += direction;
					if (currentIndex < 0) currentIndex = selectedOption.values.length - 1;
					if (currentIndex >= selectedOption.values.length) currentIndex = 0;
					nextValue = selectedOption.values[currentIndex];
				}
		}

		if (nextValue == currentValue) return;
		// Defer disk writes and FPS reconfiguration until the key is released/menu closes.
		if (!Config.setOptionValue(selectedName, nextValue, false, false)) return;
		if (Config.isCustomOption(selectedName) && !pendingCustomNames.contains(selectedName))
			pendingCustomNames.push(selectedName);
		if (selectedName == 'VSync') {
			// A boolean toggle needs only one render-thread request.
			FrameSync.request();
			updateDescriptionText();
		}
		if (selectedName == 'FPS Cap') {
			pendingFrameRate = true;
			frameRateDelay = 0.15;
		}
		refreshSelectedValue();
		if (selectedName == 'FPS Counter' && Main.fpsVar != null) {
			Main.fpsVar.visible = Config.showFPS;
		}
	}

	override function update(elapsed:Float) {
		if (controls.BACK) {
			flushPendingOptions();
			close();
			return;
		}

		var navigation = controls.UP_P || controls.DOWN_P;
		if (navigation) {
			changeSelection(controls.UP_P ? -1 : 1);
			keyRepeat.reset();
			suppressHorizontal = true;
		}

		var selectedOption = options[curSelected];
		var numeric = selectedOption.type == OptionType.INT || selectedOption.type == OptionType.FLOAT;
		var holdDirection:Int = 0;
		var pressed = controls.LEFT_P || controls.RIGHT_P;
		if (controls.LEFT_P && !controls.RIGHT_P) holdDirection = -1;
		else if (controls.RIGHT_P && !controls.LEFT_P) holdDirection = 1;
		else if (controls.LEFT && !controls.RIGHT) holdDirection = -1;
		else if (controls.RIGHT && !controls.LEFT) holdDirection = 1;

		if (!navigation && (holdDirection == 0 || pressed)) suppressHorizontal = false;
		var count = 0;
		if (hasValueText(selectedOption) && !suppressHorizontal && !navigation) {
			count = keyRepeat.tick(holdDirection, pressed, elapsed, numeric);
			if (count > 0) {
				applyOptionValue(selectedOption, holdDirection, count, keyRepeat.first);
				if (keyRepeat.first) FlxG.sound.play(Paths.sound('scrollMenu'));
			}
		} else {
			keyRepeat.reset();
		}

		if (controls.ACCEPT && nextAccept <= 0 && count == 0 && !navigation) {
			applyOptionValue(selectedOption);
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}

		// Apply the new cap once, rather than resetting Flixel's timing on every step.
		if (pendingFrameRate && (!controls.LEFT && !controls.RIGHT || navigation)) {
			frameRateDelay -= elapsed;
			if (frameRateDelay <= 0 || navigation) {
				pendingFrameRate = false;
				Config.applyFrameRate();
			}
		}

		if (selectedOption.name == 'VSync' || selectedOption.name == 'FPS Cap')
			updateDescriptionText();
		if (nextAccept > 0) nextAccept--;
		super.update(elapsed);
		syncValuePositions();
	}

	override public function destroy():Void {
		flushPendingOptions();
		super.destroy();
	}

	function changeSelection(change:Int = 0)
	{
		do {
			curSelected += change;
			if (curSelected < 0)
				curSelected = options.length - 1;
			if (curSelected >= options.length)
				curSelected = 0;
		} while (options[curSelected].isUnselectable);

		updateDescriptionText();

		var bullShit:Int = 0;

		for (item in grpOptions.members) {
			item.targetY = bullShit - curSelected;
			bullShit++;
	
			if (!options[bullShit - 1].isUnselectable) {
				item.alpha = 0.6;
				if (item.targetY == 0) {
					item.alpha = 1;
				}
				for (j in 0...checkboxArray.length) {
					var tracker:FlxSprite = checkboxArray[j].sprTracker;
					if (tracker == item) {
						checkboxArray[j].alpha = item.alpha;
						break;
					}
				}
			}
		}

		for (i in 0...valueTexts.length) {
			var valueText = valueTexts[i];
			if (valueText == null) continue;
			valueText.alpha = grpOptions.members[i].alpha;
			valueText.color = i == curSelected ? 0xFF80D6FF : FlxColor.WHITE;
		}
		syncValuePositions();
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function reloadValues() {
		for (i in 0...checkboxArray.length) {
			var checkbox:CheckboxThingie = checkboxArray[i];
			if(checkbox != null) {
				var optionName:String = options[checkboxNumber[i]].name;
				checkbox.daValue = Config.getBool(optionName);
			}
		}
	}
}

class CheckboxThingie extends FlxSprite
{
	public var sprTracker:FlxSprite;
	public var daValue(default, set):Bool;
	public var offsetX:Float = 0;
	public var offsetY:Float = 38;

	public function new(x:Float = 0, y:Float = 0, ?checked = false) {
		super(x, y);

		frames = Paths.getSparrowAtlas('checkboxThingie');
		animation.addByPrefix("unchecked", "Check Box unselected", 24, false);
		animation.addByPrefix("checked", "Check Box selecting animation", 24, false);

		antialiasing = true;
		setGraphicSize(Std.int(0.9 * width));
		updateHitbox();

		set_daValue(checked);
	}

	override function update(elapsed:Float) {
		if (sprTracker != null)
			setPosition(sprTracker.x - 130 + offsetX, sprTracker.y - 30 + offsetY);
		super.update(elapsed);
	}

	private function set_daValue(check:Bool):Bool {
		// Store the actual value; returning check alone does not update a Haxe property.
		daValue = check;
		var targetAnim = check ? "checked" : "unchecked";
		if (animation.curAnim == null || animation.curAnim.name != targetAnim)
			animation.play(targetAnim, true);

		// Both directions update the offset, including a refresh of the current value.
		if (check) offset.set(22, 90); else offset.set();
		return daValue;
	}
}
