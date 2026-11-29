## The texts of backgammon (docs/samples/backgammon/texts.ol): both languages must speak about everything, since a key missing from one of
## them would show up in the game as nothing at all, the first language is the one the game starts in, and a text that carries figures or
## a name carries all of them in each language.

import "texts.ol"
import "../lib/i18n_testlib.ol"

checkLanguages()
checkParagraphs("help")
assert(i18n.languages[1] == "fr", "French is the default language")

for code in i18n.languages do
    setLanguage(code)
    var gammon = tr("youWin")(2)
    assert(gammon <> tr("youWin")(1) and tr("youWin")(3) <> gammon, "{code}: a gammon and a backgammon are said")
    assert(tr("computerWins")(2) <> tr("computerWins")(1) and tr("sideWins")("N", 3).find("N") <> nil, "{code}: the computer's win, and a side's")
    assert(tr("sideWins")("N", 1) <> tr("sideWins")("N", 2), "{code}: a side's gammon")
    assert(tr("points")(1) <> tr("points")(2) and tr("points")(5).find("5") <> nil, "{code}: one point, and more")
    for key in ["sideCannotMove", "sideThrow", "sideMove"] do
        assert(tr(key)("N").find("N") <> nil, "{code}: {key} names the side")
    end
    assert(tr("levelOf")("L").find("L") <> nil and tr("games")(7).find("7") <> nil and tr("continue")(8).find("8") <> nil, "{code}: the figures")
    var record = tr("record")(11, 22)
    assert(record.find("11") <> nil and record.find("22") <> nil, "{code}: the wins and the losses")
    var extras = tr("extras")(33, 44, 55)
    assert(extras.find("33") <> nil and extras.find("44") <> nil and extras.find("55") <> nil, "{code}: the gammons, the backgammons and the run")
    var sides = tr("sides")(66, 77)
    assert(sides.find("66") <> nil and sides.find("77") <> nil, "{code}: both sides")
    for key in ["Easy", "Medium", "Hard"] do
        assert(len(tr("levels")[key]) > 0, "{code}: the name of {key}")
    end
end
setLanguage("fr")
assert(tr("play") == "Jouer" and tr("youWin")(2) == "Vous gagnez un gammon !" and tr("white") == "Blancs")
setLanguage("en")
assert(tr("play") == "Play" and tr("youWin")(3) == "You win a backgammon!" and tr("white") == "White", "switching to English")
print("backgammon texts ok")
