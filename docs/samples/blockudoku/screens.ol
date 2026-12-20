## The screens that replace the game (the options, the help, the catalogue of pieces, the languages) and the switches
## they hold.

func showScreen(name)
    assert(name == "game" or screens[name] <> nil, "unknown screen")
    game.screen = name
    game.screenTick = game.tick
end

## The switches of the options screen, by name: the texts shown on and off, whether it is on, and the function that
## flips it, keeps the choice for the next launch and says whether it is on now.
global menuFlags = {
    sound: {on: "menuSoundOn", off: "menuSoundOff", isOn: func() return soundSwitch.on end, flip: switchSound},
    garland: {on: "menuGarlandOn", off: "menuGarlandOff", isOn: func() return garland.on end, flip: switchGarland}
}

## Flips a switch. A tap arrives twice in the same frame (touch, then the mouse the system emulates from it), and
## a switch is the one press that is not idempotent: the gesture is marked as handled, as a change of screen does.
func flipFlag(flag)
    game.screenTick = game.tick
    if flag.flip() then
        sounds.confirm.play()
    end
end

## The buttons of a menu screen, top to bottom: {label, primary, and what a press does: lead somewhere (goes), pick a language (lang) or flip a switch}.
func optionEntries()
    var entries = []
    for entry in config.menu do
        var key = entry.text
        var toggle = nil
        if entry.flag <> nil then
            var flag = menuFlags[entry.flag]
            key = flag.isOn() and flag.on or flag.off
            toggle = func() flipFlag(flag) end
        end
        entries.push({label: tr(key), goes: entry.goes, toggle: toggle, primary: entry.primary})
    end
    return entries
end

func backToOptions(x, y)
    showScreen("options")
end

## The screens that replace the game, by name: how each is drawn and what a press on it does.
global screens = {
    options: menuScreen("options", optionEntries),
    help: helpScreen(helpParagraphs),
    pieces: {draw: drawGallery, press: backToOptions},
    language: menuScreen("menuLanguage", languageEntries)
}
