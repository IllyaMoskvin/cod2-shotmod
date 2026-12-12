// Screenshot views: save a player's exact view and state, and put them back later or in another build.
//
// Any player, from the console or a bind:
//   /openScriptMenu shot save:NAME   saves your view as NAME
//   /openScriptMenu shot NAME        restores it
// The host can also use:
//   /set shot save NAME
//   /set shot NAME
//
// While playing, or as the camera after a swap, any player can also change their soldier:
//   /openScriptMenu shot body:next       next body; also prev, a number, or part of a name
//   /openScriptMenu shot head:next       the same for heads
//   /openScriptMenu shot helmet:next     the same for helmets, including none
//   /openScriptMenu shot body            prints the current body and the choices; also head, helmet
//   /openScriptMenu shot soldier:random  lets the game pick a soldier again
//   /openScriptMenu shot soldier         prints the current body, head and helmet
//   /openScriptMenu shot swap            leaves a stand-in where you are and makes you a camera;
//                                        again puts you back in the stand-in's place and pose
// The host can use these as /set shot head next and so on. The soldier you pick stays through
// respawns until you change team, and saving a view records it.
//
// A view holds where you are and where you look, whether you're a spectator or playing, and
// whether the HUD is drawn (cg_draw2D). If playing, it also holds your team, class, held weapon,
// stance, whether you aim down the sights, and your character's body, head and helmet. Restoring
// changes only what differs, so the same shot can be restaged quickly. Several players can each
// restore their own view to stage a shot together.
//
// Views live in scriptdata/shotmod.cfg, one per line:
//   name,map,state,team,class,weapon,stance,ads,x,y,z,pitch,yaw,roll,hud,body,head,helmet
// Lines without hud leave the HUD alone, lines without body,head,helmet keep the character, and
// lines with just name,map,state,x,y,z,pitch,yaw,roll only restore where you are and where you look.
// It's a CSV file named .cfg: with sv_pure 1, the game only reads loose .cfg and .menu files.
// Saving appends a line; restoring uses the last line with that name.

init()
{
	// Menus run client commands for us: stance and aiming down the sights have no script functions.
	precacheMenu("shot");
	precacheMenu("shot_lower");
	precacheMenu("shot_raise");
	precacheMenu("shot_ads");
	precacheMenu("shot_query");

	level thread onPlayerConnect();
	level thread hostCommands();
}

onPlayerConnect()
{
	for(;;)
	{
		level waittill("connecting", player);
		player thread onMenuResponse();
	}
}

onMenuResponse()
{
	self endon("disconnect");
	for(;;)
	{
		self waittill("menuresponse", menu, response);
		if(menu != "shot")
			continue;
		args = split(response, ":");
		if(args.size > 1 && args[0] == "hud")
			self.shotHud = args[1];  // shot_query's answer
		else if(args.size > 1)
			self thread command(args[0], args[1]);
		else if(args.size)
			self thread command(args[0], undefined);
	}
}

hostCommands()
{
	setCvar("shot", "");
	for(;;)
	{
		wait 0.05;
		cmd = getCvar("shot");
		if(cmd == "")
			continue;
		setCvar("shot", "");

		players = getentarray("player", "classname");
		if(!players.size)
			continue;
		args = split(cmd, " ");
		if(args.size > 1)
			players[0] thread command(args[0], args[1]);
		else if(args.size)
			players[0] thread command(args[0], undefined);
	}
}

command(verb, arg)
{
	if(isDefined(self.shotBusy))
	{
		self iprintln("shot: busy, try again in a moment");
		return;
	}
	self.shotBusy = true;
	// The gametype's own menu script hears the same menu response. Let it finish first, or it misses
	// the menu responses this script sends it: the team and class to restore a view, or the class to
	// come back from the camera.
	waittillframeend;
	if(verb == "save" && isDefined(arg))
		self saveView(arg);
	else if(verb == "body" || verb == "head" || verb == "helmet")
		self choosePart(verb, arg);
	else if(verb == "soldier")
		self chooseSoldier(arg);
	else if(verb == "swap")
		self swap();
	else
		self restoreView(verb);
	self.shotBusy = undefined;
}

captureView()
{
	// Where you are and how you stand, as restoreView puts it back.
	view = [];
	view["state"] = self.sessionstate;
	view["team"] = "spectator";
	if(isDefined(self.pers["team"]))
		view["team"] = self.pers["team"];
	view["class"] = "none";
	if(isDefined(self.pers["weapon"]))
		view["class"] = self.pers["weapon"];
	view["weapon"] = "none";
	view["stance"] = "stand";
	view["ads"] = false;
	if(self.sessionstate == "playing")
	{
		view["weapon"] = self getCurrentWeapon();
		view["stance"] = self currentStance();
		view["ads"] = self playerADS() > 0.5;
		character = self currentCharacter();
		view["body"] = character["body"];
		view["head"] = character["head"];
		view["helmet"] = character["helmet"];
	}
	view["origin"] = self.origin;
	view["angles"] = self getPlayerAngles();
	return view;
}

saveView(name)
{
	view = self captureView();
	o = view["origin"];
	a = view["angles"];
	ads = 0;
	if(view["ads"])
		ads = 1;
	body = "none";
	head = "none";
	helmet = "none";
	if(isDefined(view["body"]))
	{
		body = view["body"];
		head = view["head"];
		helmet = view["helmet"];
	}
	hud = self queryHUD();
	line = name + "," + getCvar("mapname") + "," + view["state"] + "," + view["team"] + "," + view["class"] + "," + view["weapon"] + "," + view["stance"] + "," + ads
		+ "," + o[0] + "," + o[1] + "," + o[2] + "," + a[0] + "," + a[1] + "," + a[2] + "," + hud
		+ "," + body + "," + head + "," + helmet;

	// A new file starts with a header row
	f = openfile("shotmod.cfg", "read");
	if(f == -1)
	{
		f = openfile("shotmod.cfg", "write");
		if(f != -1)
			fprintln(f, "name,map,state,team,class,weapon,stance,ads,x,y,z,pitch,yaw,roll,hud,body,head,helmet");
	}
	else
	{
		closefile(f);
		f = openfile("shotmod.cfg", "append");
	}
	if(f == -1)
	{
		self iprintln("shot: can't write scriptdata/shotmod.cfg");
		return;
	}
	// fprintln writes its text and a comma, but no line break, so each record starts with one.
	// Reading only looks at the fields it knows, so the trailing comma doesn't matter.
	fprintln(f, "\n" + line);
	closefile(f);
	logPrint("shot: saved " + line + "\n");
	self iprintln("shot: saved " + name);
}

readView(name)
{
	f = openfile("shotmod.cfg", "read");
	if(f == -1)
		return undefined;
	view = undefined;
	for(;;)
	{
		count = freadln(f);
		if(count == -1)
			break;
		if(count < 9 || fgetarg(f, 0) != name)
			continue;
		view = [];
		view["map"] = fgetarg(f, 1);
		view["state"] = fgetarg(f, 2);
		if(count >= 14)
		{
			view["team"] = fgetarg(f, 3);
			view["class"] = fgetarg(f, 4);
			view["weapon"] = fgetarg(f, 5);
			view["stance"] = fgetarg(f, 6);
			view["ads"] = fgetarg(f, 7) == "1";
			first = 8;
			if(count > 14)
			{
				hud = fgetarg(f, 14);
				if(hud == "0" || hud == "1")
					view["hud"] = hud;
			}
			if(count >= 18 && fgetarg(f, 15) != "none" && fgetarg(f, 15) != "")
			{
				view["body"] = fgetarg(f, 15);
				view["head"] = fgetarg(f, 16);
				view["helmet"] = fgetarg(f, 17);
			}
		}
		else
			first = 3;
		view["origin"] = (number(fgetarg(f, first)), number(fgetarg(f, first + 1)), number(fgetarg(f, first + 2)));
		view["angles"] = (number(fgetarg(f, first + 3)), number(fgetarg(f, first + 4)), number(fgetarg(f, first + 5)));
	}
	closefile(f);
	return view;
}

restoreView(name)
{
	view = readView(name);
	if(!isDefined(view))
	{
		self iprintln("shot: no view named " + name + " in scriptdata/shotmod.cfg");
		return;
	}
	if(view["map"] != getCvar("mapname"))
	{
		self iprintln("shot: " + name + " is on " + view["map"]);
		return;
	}
	self closeMenu();
	self closeInGameMenu();
	if(isDefined(view["hud"]))
		self setClientCvar("cg_draw2D", view["hud"]);

	if(self applyView(view))
		self iprintln("shot: " + name);
}

applyView(view)
{
	if(view["state"] != "playing")
	{
		self spectateAt(view["origin"], view["angles"]);
		return true;
	}
	if(!isDefined(view["team"]))
	{
		// An older line: just move there
		self setOrigin(view["origin"]);
		self setPlayerAngles(view["angles"]);
		return true;
	}

	if(!self joinAs(view["team"], view["class"]))
	{
		self iprintln("shot: couldn't spawn as " + view["team"] + " with " + view["class"]);
		return false;
	}
	if(isDefined(view["body"]))
		self changeCharacter(view["body"], view["head"], view["helmet"]);
	self setOrigin(view["origin"]);
	self setPlayerAngles(view["angles"]);

	if(view["weapon"] != "none" && self getCurrentWeapon() != view["weapon"] && self hasWeapon(view["weapon"]))
	{
		self switchToWeapon(view["weapon"]);
		for(i = 0; i < 40 && self getCurrentWeapon() != view["weapon"]; i++)
			wait 0.05;
	}
	self changeStance(view["stance"]);
	self changeADS(view["ads"]);
	self setPlayerAngles(view["angles"]);
	// The helper menus close themselves, but the HUD stays hidden until the next input unless the
	// server closes menus too.
	wait 0.05;
	self closeMenu();
	self closeInGameMenu();
	logPrint("shot: " + self.name + " placed: stance " + self currentStance() + ", ads " + self playerADS() + "\n");
	return true;
}

joinAs(team, class)
{
	// The gametype's own menu handling switches team and class, the same as clicking through the menus.
	if(isDefined(self.shotStandIn))
	{
		if(self.sessionstate == "playing")
			self removeStandIn();  // respawned some other way
		else if(!self leaveCamera())
			return false;
	}
	if(self.sessionstate == "playing" && self.pers["team"] == team && isDefined(self.pers["weapon"]) && self.pers["weapon"] == class)
		return true;
	if(isDefined(self.pers["team"]) && self.pers["team"] != "spectator")
	{
		self notify("menuresponse", game["menu_team"], "spectator");
		wait 0.1;
	}
	self notify("menuresponse", game["menu_team"], team);
	wait 0.1;
	self notify("menuresponse", game["menu_weapon_" + team], class);
	for(i = 0; i < 60 && self.sessionstate != "playing"; i++)
		wait 0.05;
	logPrint("shot: " + self.name + " joined " + self.pers["team"] + " as " + self.sessionstate + "\n");
	return self.sessionstate == "playing";
}

currentCharacter()
{
	// The gametypes build a soldier from a body model, then attach a head and usually a helmet. The
	// helmet's name is kept in hatModel, which tells a lone helmet from a lone head.
	character = [];
	character["body"] = self.model;
	character["head"] = "none";
	character["helmet"] = "none";
	size = self getAttachSize();
	if(size == 1 && isDefined(self.hatModel) && self getAttachModelName(0) == self.hatModel)
		character["helmet"] = self.hatModel;
	else if(size > 0)
		character["head"] = self getAttachModelName(0);
	if(size > 1)
		character["helmet"] = self getAttachModelName(1);
	return character;
}

choosePart(part, choice)
{
	if(!self canChangeSoldier())
		return;
	parts = self soldierParts();
	choices = parts[part];
	current = self soldierLook();
	at = -1;
	for(i = 0; i < choices.size; i++)
		if(choices[i] == current[part])
			at = i;

	if(!isDefined(choice))
	{
		self iprintln("shot: " + part + " " + (at + 1) + "/" + choices.size + " " + shortName(current[part]));
		for(i = 0; i < choices.size; i++)
			self iprintln("  " + (i + 1) + " " + shortName(choices[i]));
		return;
	}
	if(choice == "next")
		at = (at + 1) % choices.size;
	else if(choice == "prev")
	{
		at--;
		if(at < 0)
			at = choices.size - 1;
	}
	else if(isDigits(choice))
	{
		at = int(number(choice)) - 1;
		if(at < 0 || at >= choices.size)
		{
			self iprintln("shot: no " + part + " " + choice + ", there are " + choices.size);
			return;
		}
	}
	else
	{
		at = findPart(choices, choice);
		if(at < 0)
		{
			self iprintln("shot: no " + part + " matches " + choice);
			return;
		}
	}
	current[part] = choices[at];
	self setSoldierLook(current["body"], current["head"], current["helmet"]);
	self iprintln("shot: " + part + " " + (at + 1) + "/" + choices.size + " " + shortName(choices[at]));
}

chooseSoldier(choice)
{
	if(!self canChangeSoldier())
		return;
	if(isDefined(choice) && choice == "random")
	{
		look = self randomLook();
		self setSoldierLook(look["body"], look["head"], look["helmet"]);
	}
	else if(isDefined(choice))
	{
		self iprintln("shot: soldier takes random, or nothing");
		return;
	}
	current = self soldierLook();
	self iprintln("shot: " + shortName(current["body"]) + ", " + shortName(current["head"]) + ", " + shortName(current["helmet"]));
}

isCamera()
{
	// Swapped to the camera, with a stand-in waiting
	return isDefined(self.shotStandIn) && self.sessionstate == "spectator";
}

soldierLook()
{
	// As the camera, the soldier to change is the stand-in, and the one you come back as.
	if(!self isCamera())
		return self currentCharacter();
	look = [];
	look["body"] = self.shotCharacter["body"];
	look["head"] = self.shotCharacter["head"];
	look["helmet"] = self.shotCharacter["helmet"];
	return look;
}

setSoldierLook(body, head, helmet)
{
	if(!self isCamera())
	{
		self changeCharacter(body, head, helmet);
		return;
	}
	self.shotCharacter["body"] = body;
	self.shotCharacter["head"] = head;
	self.shotCharacter["helmet"] = helmet;
	self.shotStandIn dress(body, head, helmet);
}

randomLook()
{
	// The gametype picks a soldier for the player; note it, and put the player's own model back.
	saved = maps\mp\_utility::saveModel();
	savedHat = self.hatModel;
	self randomSoldier();
	look = self currentCharacter();
	maps\mp\_utility::loadModel(saved);
	self.hatModel = savedHat;
	return look;
}

canChangeSoldier()
{
	if(self.sessionstate != "playing" && !self isCamera())
	{
		self iprintln("shot: spawn first to change your soldier");
		return false;
	}
	if(!isDefined(game[self.pers["team"] + "_model"]))
	{
		self iprintln("shot: this gametype doesn't say how to dress " + self.pers["team"]);
		return false;
	}
	return true;
}

soldierParts()
{
	// Only models the map precached can be worn, and scripts can't ask which those are. So ask the
	// gametype: it dresses the player as a random soldier of their team many times over, and every
	// part it uses is safe to mix. All of it happens within one frame, and the player's own soldier
	// is put back before the frame ends, so nobody sees it.
	team = self.pers["team"];
	if(isDefined(level.shotParts) && isDefined(level.shotParts[team]))
		return level.shotParts[team];

	saved = maps\mp\_utility::saveModel();
	savedHat = self.hatModel;
	parts = [];
	parts["body"] = [];
	parts["head"] = [];
	parts["helmet"] = [];
	parts["helmet"][0] = "none";  // taking the helmet off is always possible
	for(i = 0; i < 200; i++)
	{
		self randomSoldier();
		character = self currentCharacter();
		parts["body"] = addPart(parts["body"], character["body"]);
		parts["head"] = addPart(parts["head"], character["head"]);
		parts["helmet"] = addPart(parts["helmet"], character["helmet"]);
	}
	maps\mp\_utility::loadModel(saved);
	self.hatModel = savedHat;

	parts["body"] = sortParts(parts["body"]);
	parts["head"] = sortParts(parts["head"]);
	parts["helmet"] = sortParts(parts["helmet"]);
	if(!isDefined(level.shotParts))
		level.shotParts = [];
	level.shotParts[team] = parts;
	logPrint("shot: " + team + " has " + parts["body"].size + " bodies, " + parts["head"].size + " heads, "
		+ parts["helmet"].size + " helmets\n");
	return parts;
}

randomSoldier()
{
	// What the gametypes do to dress a player for their team, without saving it for respawns.
	self detachAll();
	self.hatModel = undefined;
	dress = game[self.pers["team"] + "_model"];
	self [[dress]]();
}

addPart(list, model)
{
	for(i = 0; i < list.size; i++)
		if(list[i] == model)
			return list;
	list[list.size] = model;
	return list;
}

sortParts(list)
{
	// Sorted by name, so a part keeps its number from one map load to the next. none comes first.
	for(i = 1; i < list.size; i++)
	{
		item = list[i];
		j = i;
		while(j > 0)
		{
			if(!sortsBefore(item, list[j - 1]))
				break;
			list[j] = list[j - 1];
			j--;
		}
		list[j] = item;
	}
	return list;
}

sortsBefore(a, b)
{
	if(a == "none")
		return b != "none";
	if(b == "none")
		return false;
	for(i = 0; i < a.size && i < b.size; i++)
	{
		if(a[i] == b[i])
			continue;
		return charRank(a[i]) < charRank(b[i]);
	}
	return a.size < b.size;
}

charRank(c)
{
	// Scripts can't compare strings or read character codes, so rank characters by their place here.
	order = "/_-.0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
	for(i = 0; i < order.size; i++)
		if(order[i] == c)
			return i;
	return order.size;
}

findPart(list, text)
{
	// An exact name first, then the first name that contains the text.
	for(i = 0; i < list.size; i++)
		if(list[i] == text || shortName(list[i]) == text)
			return i;
	for(i = 0; i < list.size; i++)
		if(contains(list[i], text))
			return i;
	return -1;
}

contains(s, text)
{
	for(i = 0; i + text.size <= s.size; i++)
	{
		match = true;
		for(j = 0; j < text.size && match; j++)
			if(s[i + j] != text[j])
				match = false;
		if(match)
			return true;
	}
	return false;
}

shortName(model)
{
	// xmodel/head_british_boon is shown as head_british_boon
	prefix = "xmodel/";
	if(model.size <= prefix.size)
		return model;
	for(i = 0; i < prefix.size; i++)
		if(model[i] != prefix[i])
			return model;
	out = "";
	for(i = prefix.size; i < model.size; i++)
		out += model[i];
	return out;
}

isDigits(s)
{
	if(!s.size)
		return false;
	for(i = 0; i < s.size; i++)
		if(!contains("0123456789", s[i]))
			return false;
	return true;
}

changeCharacter(body, head, helmet)
{
	// The models must be precached, which the map's own soldier types do for every variant of the team
	// it plays as. Views only restore on their own map, in their own team, so this holds unless the
	// game's or mod's soldier types changed since saving.
	current = self currentCharacter();
	if(current["body"] == body && current["head"] == head && current["helmet"] == helmet)
		return;
	self dress(body, head, helmet);
	// The gametypes respawn players with this saved model until they change team.
	self.pers["savedmodel"] = maps\mp\_utility::saveModel();
}

dress(body, head, helmet)
{
	// Works on the player and on the stand-in alike.
	// Helmet first, so the head stays the first attachment while it's detached.
	count = self getAttachSize();
	if(count > 2)
		count = 2;
	for(i = count - 1; i >= 0; i--)
		self detach(self getAttachModelName(i), self getAttachTagName(i));
	self setModel(body);
	if(head != "none")
		self attach(head, "", true);
	self.hatModel = undefined;
	if(helmet != "none")
	{
		self.hatModel = helmet;
		self attach(helmet, "", true);
	}
}

currentStance()
{
	// No script function reads stance (getEye is a fixed 40), but a trace straight down onto the
	// player stops at the top of their box: 70 standing, 50 crouched, 30 prone.
	trace = bulletTrace(self.origin + (0, 0, 80), self.origin, true, undefined);
	if(!isDefined(trace["entity"]) || trace["entity"] != self)
		return "stand";  // something overhead got in the way
	height = trace["position"][2] - self.origin[2];
	if(height > 60)
		return "stand";
	if(height > 40)
		return "crouch";
	return "prone";
}

queryHUD()
{
	// Scripts can't read a player's cvars, but a menu can test one and answer with openScriptMenu.
	self.shotHud = undefined;
	self openMenuNoMouse("shot_query");
	for(i = 0; i < 20 && !isDefined(self.shotHud); i++)
		wait 0.05;
	self closeMenu();
	self closeInGameMenu();
	if(!isDefined(self.shotHud))
	{
		logPrint("shot: " + self.name + " didn't answer shot_query\n");
		return "?";
	}
	return self.shotHud;
}

changeStance(target)
{
	order = [];
	order["stand"] = 0;
	order["crouch"] = 1;
	order["prone"] = 2;
	if(!isDefined(order[target]))
		return;
	for(i = 0; i < 6; i++)
	{
		current = self currentStance();
		if(current == target)
			return;
		if(order[current] < order[target])
			self openMenuNoMouse("shot_lower");
		else
			self openMenuNoMouse("shot_raise");
		wait 0.6;
	}
	logPrint("shot: " + self.name + " is " + self currentStance() + ", not " + target + "\n");
}

changeADS(want)
{
	for(i = 0; i < 3; i++)
	{
		if((self playerADS() > 0.5) == want)
			return;
		self openMenuNoMouse("shot_ads");
		wait 0.5;
	}
	logPrint("shot: " + self.name + " ads is " + self playerADS() + ", not " + want + "\n");
}

spectateAt(origin, angles)
{
	// Switch to spectator through the gametype, then spawn where the view was.
	if(self.sessionstate != "spectator")
	{
		self notify("menuresponse", game["menu_team"], "spectator");
		wait 0.1;
	}
	self floatAt(origin, angles);
}

floatAt(origin, angles)
{
	// Spawn as a spectator here, keeping the team. Every gametype defines its own spawnSpectator, so
	// this script can't call theirs; this does what they do.
	self notify("spawned");
	self notify("end_respawn");
	resettimeout();
	self stopShellshock();
	self stoprumble("damage_heavy");
	self.sessionstate = "spectator";
	self.spectatorclient = -1;
	self.archivetime = 0;
	self spawn(origin, angles);
}

swap()
{
	// Toggles between playing your soldier and a spectator camera. Going to the camera leaves a
	// stand-in: a copy of your soldier as they stand, the way the game leaves a body when a player
	// dies. Coming back puts you where the stand-in was, posed the same, and remembers the camera.
	if(isDefined(self.shotStandIn))
	{
		if(self.sessionstate == "spectator" && isDefined(self.pers["team"]) && self.pers["team"] == self.shotCharacter["team"])
		{
			self.shotCamera = self captureView();
			if(self applyView(self.shotCharacter))
				self iprintln("shot: swapped to your soldier");
			else if(isDefined(self.shotStandIn))
				self iprintln("shot: still the camera; swap again to retry");
			return;
		}
		// Joined another team or respawned through the menus since: start over from here.
		self removeStandIn();
	}
	if(self.sessionstate != "playing")
	{
		self iprintln("shot: spawn first, then swap to leave a stand-in and look at it");
		return;
	}
	self.shotCharacter = self captureView();
	self.shotStandIn = self cloneplayer(0);
	self.shotStandIn.hatModel = self.hatModel;
	self thread armStandIn(self.shotStandIn, self.shotCharacter["weapon"]);
	self thread removeStandInOnDisconnect(self.shotStandIn);
	if(isDefined(self.shotCamera))
		camera = self.shotCamera;
	else
		camera = cameraBehind(self.shotCharacter);
	self floatAt(camera["origin"], camera["angles"]);
	logPrint("shot: " + self.name + " left a stand-in at " + self.shotCharacter["origin"] + ", stance " + self.shotCharacter["stance"] + "\n");
	self iprintln("shot: swapped to the camera");
}

armStandIn(standIn, weapon)
{
	// The copy is the game's dead body, and the dead drop their weapon. Attaching the weapon to its
	// hand doesn't show, so put the weapon's world model where the hand is, as a model of its own.
	// A thread of its own, so a failure here can't hold up the swap.
	if(weapon == "none" || weapon == "")
		return;
	model = getWeaponModel(weapon);
	if(!isDefined(model) || model == "")
	{
		logPrint("shot: no world model for " + weapon + "\n");
		return;
	}
	wait 0.05;  // let the copy take its pose
	if(!isDefined(standIn) || !isDefined(self.shotStandIn) || self.shotStandIn != standIn)
		return;
	// Multiplayer scripts can find a tag but not how it's turned. The left hand holds the front of a
	// rifle, so the gun points from the right hand to the left. A pistol is held in the right hand
	// alone: point it where the player looked.
	origin = standIn getTagOrigin("tag_weapon_right");
	left = standIn getTagOrigin("tag_weapon_left");
	apart = distance(origin, left);
	angles = self.shotCharacter["angles"];
	if(apart > 4 && apart < 40)
		angles = vectorToAngles(left - origin);
	logPrint("shot: stand-in holds " + model + " at " + origin + ", angles " + angles + ", hands " + apart + " apart; stand-in at "
		+ standIn.origin + "\n");
	gun = spawn("script_model", origin);
	gun.angles = angles;
	gun setModel(model);
	standIn.shotWeapon = gun;
}

cameraBehind(view)
{
	// The first camera looks over the soldier's shoulder, a few steps back, short of any wall.
	eye = view["origin"] + (0, 0, 60);
	away = maps\mp\_utility::vectorScale(anglesToForward((0, view["angles"][1], 0)), -120);
	trace = bulletTrace(eye, eye + away, false, undefined);
	distance = 120 * trace["fraction"] - 16;
	if(distance < 0)
		distance = 0;
	camera = [];
	camera["origin"] = eye + maps\mp\_utility::vectorScale(away, distance / 120);
	camera["angles"] = (15, view["angles"][1], 0);
	return camera;
}

leaveCamera()
{
	// Back from the camera: the gametype spawns the player again, as it does after dying, with the
	// team, class and soldier they kept while away. The stand-in stays until that works, so a
	// failed attempt can be tried again.
	team = self.shotCharacter["team"];
	class = self.shotCharacter["class"];
	if(!isDefined(self.pers["team"]) || self.pers["team"] != team)
	{
		self removeStandIn();  // changed team through the menus: joining as usual will do
		return true;
	}
	was = "undefined";
	if(isDefined(self.pers["weapon"]))
		was = self.pers["weapon"];
	attempts = 0;
	while(attempts < 3 && self.sessionstate != "playing")
	{
		attempts++;
		self.pers["weapon"] = undefined;
		self notify("menuresponse", game["menu_weapon_" + team], class);
		for(i = 0; i < 10 && self.sessionstate != "playing"; i++)
			wait 0.05;
	}
	if(!isDefined(self.pers["weapon"]))
		self.pers["weapon"] = class;
	logPrint("shot: " + self.name + " back from the camera as " + self.sessionstate + " after " + attempts + " tries: team "
		+ self.pers["team"] + ", class " + class + " (was " + was + ")\n");
	if(self.sessionstate != "playing")
		return false;
	self removeStandIn();
	return true;
}

removeStandIn()
{
	self notify("shot_standin_removed");
	if(isDefined(self.shotStandIn))
		self.shotStandIn deleteStandIn();
	self.shotStandIn = undefined;
}

deleteStandIn()
{
	if(isDefined(self.shotWeapon))
		self.shotWeapon delete();
	self delete();
}

removeStandInOnDisconnect(standIn)
{
	self endon("shot_standin_removed");
	self waittill("disconnect");
	if(isDefined(standIn))
		standIn deleteStandIn();
}

split(s, separator)
{
	// The built-in strtok returns garbled words in a listen server, so split by hand
	out = [];
	word = "";
	for(i = 0; i < s.size; i++)
	{
		if(s[i] == separator)
		{
			if(word != "")
				out[out.size] = word;
			word = "";
		}
		else
			word += s[i];
	}
	if(word != "")
		out[out.size] = word;
	return out;
}

number(s)
{
	// Scripts can't parse numbers, but cvars can
	setCvar("shot_tmp", s);
	return getCvarFloat("shot_tmp");
}
