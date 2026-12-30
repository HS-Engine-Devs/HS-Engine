package system;

import game.Event.ChartEvent;
import system.Section.SwagSection;
import haxe.Json;
import haxe.format.JsonParser;
import lime.utils.Assets;

#if sys
import sys.io.File;
import sys.FileSystem;
#end

using StringTools;

typedef SwagSong =
{
	var song:String;
	var notes:Array<SwagSection>;
	var ?events:Array<ChartEvent>;
	var bpm:Float;
	var needsVoices:Bool;
	var speed:Float;

	var player1:String;
	var player2:String;
	var ?gfVersion:String;
	var ?stage:String;
    var ?noteSkin:String;
    var ?tempoAutomation:Array<system.TempoMap.TempoPoint>;
	var validScore:Bool;
}

class Song
{
	public var song:String;
	public var notes:Array<SwagSection>;
	public var bpm:Float;
	public var needsVoices:Bool = true;
	public var speed:Float = 1;

	public var player1:String = 'bf';
	public var player2:String = 'dad';

	public function new(song, notes, bpm)
	{
		this.song = song;
		this.notes = notes;
		this.bpm = bpm;
	}

	public static function loadFromJson(jsonInput:String, ?folder:String):SwagSong
	{
		var rawJson = null;

		#if sys
		var moddyFile:String = ModPaths.data("charts/" + folder.toLowerCase() + '/' + jsonInput.toLowerCase());
		if(ModPaths.exists(moddyFile)) {
		    rawJson = ModPaths.readContent(moddyFile).trim();
		}
		#end

		if(rawJson == null) {
			#if sys
			rawJson = File.getContent(Paths.json("charts/" + folder.toLowerCase() + '/' + jsonInput.toLowerCase())).trim();
			#else
			rawJson = Assets.getText(Paths.json("charts/" + folder.toLowerCase() + '/' + jsonInput.toLowerCase())).trim();
			#end
		}

		while (!rawJson.endsWith("}"))
		{
			rawJson = rawJson.substr(0, rawJson.length - 1);
			// LOL GOING THROUGH THE BULLSHIT TO CLEAN IDK WHATS STRANGE
		}

		// FIX THE CASTING ON WINDOWS/NATIVE
		// Windows???
		// Logger.log(songData);

		// Logger.log('LOADED FROM JSON: ' + songData.notes);
		/* 
			for (i in 0...songData.notes.length)
			{
				Logger.log('LOADED FROM JSON: ' + songData.notes[i].sectionNotes);
				// songData.notes[i].sectionNotes = songData.notes[i].sectionNotes
			}

				daNotes = songData.notes;
				daSong = songData.song;
				daBpm = songData.bpm; */

		return parseJSONshit(rawJson);
	}

	public static function parseJSONshit(rawJson:String):SwagSong
	{
		var swagShit:SwagSong = cast Json.parse(rawJson).song;
		swagShit.validScore = true;
        if (swagShit.notes != null) for (section in swagShit.notes)
            if (TimeSignature.read(section) != null)
                section.lengthInSteps = TimeSignature.sectionLength(section);
		return swagShit;
	}
}
