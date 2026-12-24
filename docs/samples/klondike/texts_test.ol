## The words of Klondike in both languages, with those every patience game has.

import "texts.ol"
import "../lib/cardtexts.ol"
import "../lib/i18n_testlib.ol"

usePatienceTexts(KLONDIKE_TEXTS, "klondike_test.language")
checkLanguages()
for code in i18n.languages do
    assert(#i18n.texts[code].help == #KLONDIKE_TEXTS[code].help + 1, "{code}: how a table is played follows the rules")
    checkParagraphList(code, i18n.texts[code].help, i18n.texts.fr.help)
end
print("klondike texts: ALL GREEN")
