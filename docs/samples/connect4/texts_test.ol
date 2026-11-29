## The texts of Connect Four (docs/samples/connect4/texts.ol): both languages must speak about everything, since a key missing from one of
## them would show up in the game as nothing at all, the first language is the one the game starts in, and a text that carries figures
## carries all of them in each language.

import "texts.ol"
import "../lib/i18n_testlib.ol"

checkLanguages()
checkParagraphs("help")
assert(i18n.languages[1] == "fr", "French is the default language")

for code in i18n.languages do
    setLanguage(code)
    assert(tr("youPlay")("L", "C").find("L") <> nil and tr("youPlay")("L", "C").find("C") <> nil, "{code}: the level and the colour")
    assert(tr("levelOf")("L").find("L") <> nil, "{code}: the level")
    var record = tr("record")(11, 22, 33)
    assert(record.find("11") <> nil and record.find("22") <> nil and record.find("33") <> nil, "{code}: the three counts")
    var best = tr("bestRun")(44, "F")
    assert(best.find("44") <> nil and best.find("F") <> nil, "{code}: the run and the fastest win")
    assert(tr("moves")(55).find("55") <> nil and tr("continue")(66).find("66") <> nil, "{code}: the figures")
    for key in ["Easy", "Medium", "Hard"] do
        assert(len(tr("levels")[key]) > 0, "{code}: the name of {key}")
    end
end
setLanguage("fr")
assert(tr("play") == "Jouer" and tr("levels").Medium == "Moyen")
setLanguage("en")
assert(tr("play") == "Play" and tr("levels").Medium == "Medium", "switching to English")
print("connect4 texts ok")
