## The words of FreeCell in both languages, with those every patience game has.

import "texts.ol"
import "../lib/cardtexts.ol"
import "../lib/i18n_testlib.ol"

usePatienceTexts(FREECELL_TEXTS, "freecell_test.language")
checkLanguages()
for code in i18n.languages do
    assert(#i18n.texts[code].help == #FREECELL_TEXTS[code].help + 1, "{code}: how a table is played follows the rules")
    checkParagraphList(code, i18n.texts[code].help, i18n.texts.fr.help)
end
print("freecell texts: ALL GREEN")
