## The screens that replace the game (the options, the help, the catalogue of pieces, the languages) and the switch
## they hold.

func showScreen(name)
    assert(name == "game" or screens[name] <> nil, "unknown screen")
    game.screen = name
    game.screenTick = game.tick
end

## A tap arrives twice in the same frame (touch, then the mouse the system emulates from it), and a switch is the one
## press that is not idempotent: the gesture is marked as handled, as a change of screen does.
func toggleSound()
    game.screenTick = game.tick
    if switchSound() then
        sounds.confirm.play()
    end
end

func optionEntries()
    return [
        {label: tr("menuHelp"), goes: "help"},
        {label: tr("menuPieces"), goes: "pieces"},
        {label: tr("menuLanguage"), goes: "language"},
        {label: if soundSwitch.on then tr("menuSoundOn") else tr("menuSoundOff"), toggle: toggleSound},
        {label: tr("menuBack"), goes: "game", primary: true}
    ]
end

## The screens that replace the game, by name: how each is drawn and what a press on it does.
global screens = {
    options: menuScreen("options", optionEntries),
    help: helpScreen(helpParagraphs),
    pieces: {draw: drawGallery, press: backToOptions},
    language: menuScreen("menuLanguage", languageEntries)
}
