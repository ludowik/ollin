# Ollin — Scripting Language
> Minimaliste · Expressif · Dynamiquement typé · Compilé · Embarquable

## Collaboration

**Langue et format de réponse (règle permanente)** : répondre **toujours en
français**. Les rapports, revues de code, synthèses et résultats sont rendus en
**texte lisible** (titres, listes, prose) — **jamais** de JSON brut ni de dump de
structure de données comme livrable à l'utilisateur, même si un outil/skill
produit du JSON en interne (le convertir en rapport lisible avant de le présenter).

**Langue du DÉPÔT : anglais, SANS exception de contenu (règle permanente)**. Tout ce qui est
écrit dans le dépôt est en anglais : identifiants C++ et Ollin, commentaires (en-tête comme
corps), messages d'erreur du moteur, textes affichés par la web app et par les exemples, prose
du tutoriel, libellés des données, messages des scripts de test et d'outillage. Un identifiant
ne mélange JAMAIS les deux langues (`voice_sonne`, `leves_masque` étaient des fautes).
Le français ne subsiste que dans **nos échanges** — mes réponses à l'utilisateur (cf. ci-dessus)
— et dans les fichiers qui PORTENT ces échanges : **CLAUDE.md** et `.claude/` (consignes,
skills, hooks). Il n'y a plus de frontière « ce qui s'adresse au lecteur francophone » : la
documentation destinée à l'utilisateur d'Ollin est en anglais comme le reste.
Cette frontière est **ARRÊTÉE** : ne plus proposer de traduire ces deux-là, ni redemander
confirmation.

**Comment on VÉRIFIE (méthode arrêtée)** : pas une liste de mots français écrite de mémoire — j'en
ai fait trois, chacune ratant ce que les autres trouvaient. Le contrôle est un **dictionnaire** :
chaque mot de la prose (commentaires et chaînes) est soumis à `aspell --lang en`, et les mots qu'il
refuse sont soumis à `aspell --lang fr`. Refusé par l'anglais ET accepté par le français ⇒ français,
sans que j'aie à devenir la source de vérité. Les identifiants passent par le même filtre, découpés
en mots (`snake_case`, `camelCase`). Il faut écarter à la main une trentaine de jetons de code que le
français accepte par hasard (`px`, `regs`, `dur`, `env`, `frac`…) et quelques mots anglais que le
dictionnaire américain refuse (`initialiser`, `recentre`, `DOM`, `CORS`). Cette passe a trouvé
**une centaine** d'occurrences que mes listes avaient manquées, dont des chaînes affichées à
l'utilisateur.

**Ce qui reste accentué N'EST PAS du français** (vérifié, ne pas « corriger ») : les données
de test UTF-8 (`"café"`, `"ÉÀÙÇ"` dans `tests/regressions/modules/string.ol` ; `"café"` et `"straße"` dans le
tutoriel), les plages Latin-1 de `string_module.cpp` (`à..þ`), le jeu de caractères de
`tools/gen_ui_font.cpp`, et le code généré ou vendorisé (`font_sans.h`, `font_mono.h`,
`docs/vendor/`, `docs/wasm/`, `libs/robin_hood.h`).

**Exception à l'anglais, voulue par l'utilisateur : le MULTILINGUE** (règle permanente). Le moteur et les applications
(exemples compris) peuvent gérer plusieurs langues, et ce que cela exige est du texte DANS ces langues. Un texte écrit
dans une autre langue que l'anglais est donc légitime à une seule condition : c'est de la DONNÉE d'une fonctionnalité
multilingue, rangée dans une table ou un fichier que la fonctionnalité choisit selon la langue demandée (un nom de jour,
un libellé d'interface, un texte d'aide), et non de la prose que le code s'adresse à lui-même. Ne pas la traduire, ne pas
la signaler à la passe de dictionnaire, accents compris. Ce qui ne change JAMAIS : les identifiants, les commentaires, les
messages d'erreur du moteur et la documentation restent en anglais, y compris dans les fichiers de données localisées ; et
une langue de plus s'ajoute dans la table, avec ses textes dans cette langue, sans toucher au code qui la lit. Les cas
actuels, qui ne limitent pas la règle :
- les textes de Blockudoku et de Sudoku (`docs/samples/blockudoku/texts.ol`, `docs/samples/sudoku/texts.ol` et leurs tests
  `texts_test.ol`), le français étant la langue par défaut de ces jeux et l'anglais la seconde ;
- les textes de la météo (`docs/samples/weather/texts.ol`, vérifiés par `weather_test.ol`), même répartition : français par défaut, anglais en second ;
- les textes de Connect Four et de Backgammon (`docs/samples/connect4/texts.ol`, `docs/samples/backgammon/texts.ol` et leurs `texts_test.ol`), même répartition ; la langue se choisit par deux boutons du titre (`lib/i18n.ol`, `nextLanguage` pour la touche L) ;
- les noms des jours et des mois de `date.weekdayName` et `date.monthName` (tables de `src/modules/date_module.cpp` et
  tests de `tests/regressions/modules/date.ol`), l'anglais étant la langue par défaut du moteur.

**Style de rédaction (règle permanente)** : écrire des **phrases complètes** en
français correct. Le style télégraphique est proscrit : pas de fragments sans
verbe (« Vérifié : … », « Corrigé et poussé. »), pas de listes de mots-clés en
guise d'explication. Rester **simple, précis et concis** — des phrases courtes et
claires plutôt que de longs développements. Éviter les anglicismes fabriqués
(« differ » un fichier, une sortie « diffée ») : dire « comparer les sorties ».
Ne pas inventer de jargon interne pour désigner les artefacts du projet (un
fichier de test est un « script de test », pas une « torture »).

Avant d'agir, délimiter le périmètre exact de la demande. Si plusieurs
interprétations raisonnables divergent — surtout si l'une déborde de la cible —
poser une question de clarification **brève** avant de coder ; ne pas deviner
large. Ne modifier que ce qui est demandé (pas de refactor/nettoyage collatéral
non sollicité). Agir sans confirmation seulement si l'intention est univoque.

**Une revue se CORRIGE (règle permanente)** : tout constat produit par une revue de code
— `/code-review`, `/simplify`, ou une relecture demandée en clair — est corrigé dans le même
tour, sans demander confirmation. La question « veux-tu que je corrige ? » est proscrite : la
réponse est toujours oui. Seule exception, à énoncer en une ligne : un constat dont la
correction changerait un comportement voulu ou déborderait largement du périmètre revu.

**Ne pas se répéter — DRY (règle permanente, décidée par l'utilisateur)** : ne jamais recopier une règle, une
formule ou un morceau de code qui existe déjà ou qui vient d'être écrit ailleurs. Avant d'écrire, chercher l'existant
et l'appeler ; si trois lignes se retrouvent à deux endroits, les sortir en UNE fonction ; si un exemple refait à la
main ce que le moteur sait (comme la perspective de la caméra, d'où `gfx.project`), c'est au MOTEUR de le donner.
Un constat de revue qui nomme une duplication ne s'écarte pas au motif que sa correction demande une fonction neuve.

**`todo.md` n'est PAS à Claude (règle permanente)** : ne jamais le lire pour se donner
du travail, ne jamais l'éditer, ne jamais proposer ce qu'il contient. Traiter uniquement
ce que l'utilisateur demande.

**Plan ⇒ pas d'implémentation sans GO explicite (règle permanente).** Une demande
de *plan* (ou « plan pour… ») n'autorise JAMAIS à coder. Ne commencer l'implémentation
qu'après un **GO explicite** de l'utilisateur (« GO », « implémente », « vas-y »).
Répondre à mes questions de cadrage/design **ne vaut pas** GO. En cas de doute,
demander — ne pas deviner.

**« next » = une PROPOSITION, pas un chantier (règle permanente).** Sur « next » (ou
« suivant »), présenter **un** point précis à corriger, expliquer ce qui cloche et, quand
plusieurs chemins existent, les exposer — puis **attendre le choix de l'utilisateur**.
Ne jamais enchaîner l'implémentation de son propre chef : « next » n'a jamais valu GO.

## Règle obligatoire : écrire du code Ollin

Avant d'écrire **tout** fichier `.ol`, lire dans cet ordre :
1. `docs/grammar.ebnf` — syntaxe formelle du langage
2. `tests/syntax.ol` — exemples de référence

Tester ensuite avec `./build/ollin <script>` avant tout build WASM.  
Ces deux étapes sont **non négociables**, quelle que soit la taille du script.

## Stack
- Implémentation : **C++17**
- Build : **CMake** (cross-platform)
- Compilateurs supportés : **GCC et Clang**, indifféremment (seule contrainte : le *computed-goto*, extension GNU absente de MSVC — voir « Règle computed-goto »)
- Cibles : Windows, Linux, macOS, iOS, Android, wasm
- La cible **wasm** compile avec **Clang** : `emcc` n'est pas un compilateur mais une enveloppe autour de LLVM/Clang (`$EMSDK/upstream/bin/clang`). Le computed-goto y fonctionne donc, et le playground exécute la **même** VM que le binaire natif — aucun repli vers un `switch`.
- Runtime : **bytecode custom + VM register-based** (instructions 64-bit format ABC/ABx/Bx)

## Architecture (pipeline strict, modules indépendants)

```
source .ol
  → Lexer     → std::vector<Token>          (token.h)
  → Parser    → Program (AST)               (ast.h)
  → Compiler  → Chunk (bytecode)            (chunk.h)
  → VM        → exécution (register-based)
```

Chaque module ne connaît que les types qu'il consomme/produit.  
Les types partagés (`token.h`, `ast.h`, `chunk.h`) n'ont aucune dépendance entre eux.

## Structure des fichiers

```
ollin/
├── CLAUDE.md
├── CMakeLists.txt
├── src/
│   ├── token.h        types Token (partagé Lexer → Parser)
│   ├── ast.h          nœuds AST  (partagé Parser → Compiler)
│   ├── opcode.h       format d'instruction 64-bit (make*/i*) + enum Op
│   ├── chunk.h/.cpp   bytecode (code, constantes dédupliquées, identifiants, funcs) — Compiler → VM
│   ├── value.h        Value taguée 16 o (ref-count, pivot T_STRING) + numValue/isFalsy
│   ├── string_table.h internement des chaînes (InternedStr, refcount)
│   ├── utf8.h         décodage UTF-8 partagé (utf8Count/ByteOffset/Step) — len, string.char/substr par codepoint
│   ├── closure.h      Upvalue + Closure (inclus en bas de value.h)
│   ├── coroutine.h/.cpp  le type `Coroutine` (inclus en bas de value.h) ; le code de création, reprise, cession et libération (cf. « Coroutines (implémentation) »)
│   ├── lexer.h/.cpp
│   ├── parser.h/.cpp
│   ├── compiler.h/.cpp
│   ├── vm.h/.cpp
│   ├── source_registry.h/.cpp  registre de sources en mémoire (imports, playground)
│   ├── rng.h          le générateur aléatoire (splitmix64, `Rng`) : hasard du moteur, table du bruit de Perlin, bruit de chaque voix du son, et la classe `Random` (modules/random_module.cpp) qui en donne un exemplaire à un script
│   ├── collections/   array.h/.cpp, map.h/.cpp (+ ValueHash/ValueEqual), iterator.h, range.h
│   ├── shaders/       lit.vert / lit.frag (la 3D), fxaa.frag (la composition), sdf.frag (le texte) — le GLSL, EMBARQUÉ (cf. « Shaders »)
│   ├── modules/       modules natifs : core, math, string, color, date, window, mouse, keyboard,
│   │                  gfx (fichiers graphics_* ; graphics_module = 2D/fenêtre/boucle + graphics3d = 3D + graphics_quat = classe Quat, frontière graphics_internal.h ; graphics_stub = nil sans raylib),
│   │                  image (+ image_stub), ui (+ ui_stub), tween, https (+ https_internal.h : moteur web ou stub), json, file, + modules.h/.cpp, module_utils.h
│   │                  array_module = pseudo-méthodes des tableaux ET module global `array` (le même objet)
│   ├── main.cpp       point d'entrée natif — pipeline Lexer | Parser | Compiler | VM ; `ollin --dump <script>` affiche le bytecode au lieu d'exécuter, `ollin --opcodes` la liste des opcodes
│   ├── disasm.h/.cpp  le désassembleur de `--dump` (binaire natif seulement)
│   └── wasm_main.cpp  point d'entrée WASM (playground)
├── tests/             suite du MOTEUR (`bash tests/run.sh`) : syntax.ol, regressions/ (un fichier par domaine), test_errors.sh, les gardes + fixtures (utils_test*.ol, config.ol). Les tests des EXEMPLES n'y sont pas : cf. « Tests des exemples »
├── tools/             outillage : update_build_date.py (date de build, appelé en post-build CMake),
│                      native-gfx.sh (build raylib desktop → build-gfx/), run-headless.sh (exécution Xvfb),
│                      cm-entry.js (point d'entrée du bundle CodeMirror, esbuild via npm/CI),
│                      build-wasm.sh (build WASM via emscripten, 2ᵉ config CMake → docs/wasm/ ; cf. cible `wasm`),
│                      gen_rubik_glb.py (engendre docs/samples/rubik.glb — cube 3×3 texturé par un
│                      ATLAS ; l'image PNG est écrite par le script, cf. plus bas),
│                      gen_teapot_glb.py (engendre docs/samples/teapot.glb — la théière d'Utah,
│                      pavée depuis ses 32 patchs de Bézier ; le JEU DE DONNÉES est dans le script,
│                      donc aucun réseau, cf. plus bas),
│                      gen_terrain_glb.py (engendre docs/samples/terrain.glb — lancé à la MAIN,
│                      modèle À NOUS ; le seul de « 3D models » à porter une couleur par sommet),
│                      gen_stratos_glb.py (engendre docs/samples/rally/stratos.glb, la carrosserie
│                      de la voiture de Rally — lancé à la MAIN, modèle À NOUS, couleurs par sommet),
│                      convert_suzanne_obj.py (convertit le Suzanne de Khronos en
│                      docs/samples/suzanne.obj — lancé à la MAIN, réclame le réseau ; le script
│                      EST la trace de provenance d'un modèle emprunté, cf. plus bas),
│                      convert_earth_textures.py (idem pour les trois cartes de docs/samples/earth/ : le sol, les nuages et les villes
│                      de nuit — le Blue Marble de la NASA et des images voisines, pris dans le paquet
│                      npm three-globe ; la licence des
│                      images n'est pas LISIBLE d'ici, cf. l'en-tête du script ; le script refuse d'écrire si la carte ne
│                      montre pas le Sahara, le Pacifique, le Groenland… aux bons endroits),
│                      convert_dragon_glb.py (idem pour docs/samples/dragon.glb — dragon de
│                      Stanford, licence NON commerciale, cf. plus bas),
│                      convert_helmet_glb.py (idem pour docs/samples/helmet.glb — Damaged Helmet,
│                      crédit obligatoire et NON commercial, cf. plus bas),
│                      convert_frog_data.py (engendre docs/samples/frog/{tiles,arcade}.ol — les images et les voies du jeu
│                      d'arcade de 1981, décodées depuis l'analyse publiée par Computer Archeology ; lancé à la MAIN, réclame le
│                      réseau ; les images sont l'œuvre de Konami, gardées pour l'usage de l'utilisateur, décision de sa part ;
│                      le script EST la trace de provenance),
│                      fetch_colecovision.py (récupère le BIOS et les 200 cartouches du jeu No-Intro de archive.org dans
│                      docs/samples/colecovision/ et écrit library.ol — lancé à la MAIN, réclame le réseau ; les ROMs sont à leurs
│                      éditeurs, gardées pour l'usage de l'utilisateur, décision de sa part ; le script EST la trace de provenance),
│                      fetch_console_art.py (récupère sur Wikimedia Commons une photo de chaque console émulée et en fait l'image de fond du menu
│                      `<émulateur>/menu.jpg` et la tuile de l'écran principal ; lancé à la MAIN, réclame le réseau ; les photos sont à leurs auteurs
│                      (domaine public, CC0, CC BY-SA), crédits dans docs/samples/console-photos.md ; gen_sample_icons.js ne les touche pas),
│                      gltf_util.py (plomberie glTF partagée par les trois convertisseurs),
│                      test-https-browser.js (essaie le moteur WASM du module https contre un vrai serveur HTTPS local, dans
│                      Chromium — à la MAIN, cf. « Modules `https` et `json` »),
│                      serve-docs.js (le serveur statique de `docs/` que partagent les outils à la main : un seul tableau de types, des contenus
│                      servis de la mémoire pour les programmes d'essai),
│                      test-file-browser.js (essaie `file.read` dans Chromium : un exemple, le sélecteur du playground, la remise à zéro
│                      entre deux programmes — à la MAIN) et test-github-roundtrip.js (envoie puis relit un projet par un GitHub FACTICE en
│                      mémoire : une ressource binaire doit revenir octet pour octet — à la MAIN, sans navigateur),
│                      test-keyboard-browser.js (essaie `keyboard.typed`, `show` et `hide` dans Chromium, clavier de
│                      bureau puis écran tactile émulé — à la MAIN, cf. « Texte saisi »),
│                      gen_cpp_source.py (engendre docs/samples/{lexer,parser}/cpp_source.ol — le texte des fonctions de
│                      lexer.cpp et de parser.cpp que les deux animations suivent ligne à ligne ; ne pas l'éditer à la
│                      main, cf. check_trace_source.sh),
│                      gen_sample_icons.js (engendre les vignettes de l'écran principal, docs/samples/icons/ —
│                      lancé à la MAIN, cf. « Écran principal »),
│                      ollin-vscode/ (extension VS Code, colorisation)
├── bench/             benchmarks (.ol / .lua / .py / .java, LuaJIT rejouant les .lua) + icount.sh (compte d'instructions) + opcost.sh (coût d'UNE opération en instructions) + lib.sh (la plomberie commune de bench_all.sh, icount.sh et opcost.sh)
└── docs/              la web app servie par GitHub Pages, rangée par RÔLE
    ├── index.html     le shell de la SPA ; app.js est le routeur. playground.html et run.html
    │                  ne sont que des redirections vers les routes par hash
    ├── views/         une vue = un fragment .html (CSS + markup) + un module .js
    ├── lib/           les modules partagés : cm-* (CodeMirror) et pg-* (projets, exécution,
    │                  GitHub, formateur…), importés par les vues et par app.js
    ├── css/           app-bar.css (la barre des trois vues) et fonts.css
    ├── icons/         logo.svg et les trois PNG de l'installation en application
    ├── fonts/ vendor/ assets/ data/   polices, CodeMirror bundlé, images, relevés de perf
    ├── grammar.ebnf   la référence de la syntaxe (lue aussi par check_grammar_coverage.sh)
    ├── wasm/          ollin.js + ollin.wasm, l'artefact servi
    └── samples/       un exemple d'UN fichier est posé à plat ; un exemple de PLUSIEURS fichiers
                       a son propre dossier (invaders/, voxel_world/, model_3d/, primitives_3d/,
                       transforms_3d/, lexer/, parser/) avec SES données (les six modèles 3D sont
                       dans model_3d/), et une bibliothèque partagée vit dans samples/lib/
                       (trackball.ol, starfield.ol, stage.ol — la scène des deux animations)
```

## Web app monopage (docs/)

Le site (`docs/`) est une **SPA** : une seule page hôte, plusieurs vues montées à la demande.

- `docs/index.html` — **shell** minimal : `#view` (point de montage) + `<canvas id="canvas">` partagé (rangé dans `#canvas-home` hors exécution) ; charge `app.js`.
- **Installation en application** (`docs/manifest.webmanifest`, déclaré par le shell) : sans manifeste
  annonçant `display: "standalone"`, le « Ajouter au Dock » de Safari sous macOS garde ses commandes
  de navigation dans la fenêtre, et cette bande recouvre notre propre barre d'outils — les boutons
  s'affichent mais les clics partent au navigateur, pas à la page (signalé par l'utilisateur). Les
  icônes PNG (`icon-192`, `icon-512`, `apple-touch-icon`) sont **engendrées depuis `logo.svg`** :
  sans elles, Safari prend une capture de la page comme icône. ⚠ Safari lit le manifeste **à
  l'installation** : une application déjà posée sur le Dock doit être retirée puis rajoutée.
  ⚠ **Une fenêtre d'application macOS est disposée de DEUX façons par Safari**, et c'est ce qui a
  coûté cinq corrections : au lancement la page remplit la fenêtre et la barre de titre est dessinée
  PAR-DESSUS (donc par-dessus notre barre), tandis qu'après un aller-retour en plein écran Safari
  pose la page SOUS la barre de titre (réserver de la place y donnait un espace mort). Mesuré sur le
  Mac de l'utilisateur via la section « This window » de `#/perf` : fenêtre `1536 × 930` dans les
  deux cas, page `1536 × 930` au lancement contre `1536 × 898` au retour. Le critère est donc
  `outerHeight − innerHeight` : nul, la barre est au-dessus de la page ; 32, elle est déjà réservée.
  Cette différence est un OUI/NON et **jamais** une hauteur — la lire comme une hauteur rendait un
  écart double au retour du plein écran, les valeurs lues pendant l'animation décrivant une autre
  fenêtre. `app.js` la mesure (`--mac-titlebar-measured`, relu 600 ms après le dernier `resize`),
  `app-bar.css` ne l'applique qu'en `display-mode: standalone`, et `--inset-top` (unique pour les
  vues, appliqué par `.app-bar`) ne contient QUE cette hauteur : pas de `env(safe-area-inset-top)`. ⚠ Les routes `run` et `play`
  posent `viewport-fit=cover` (`ROUTES`, app.js ; le viewport par défaut ne le fait pas) : on ne sait pas si iOS l'honore quand la
  balise est modifiée après le chargement, la barre de `run` étant vue correctement placée sur un iPhone SANS cette marge.
  ⚠ **La bande vide au-dessus de la barre après une rotation, sur iPhone, venait de `lib/pg-viewport.js`** (téléphones, vues `run` et
  `playground`), qui recale le corps sur le viewport visuel : iOS rapporte après une rotation un `offsetTop` faux, de l'ordre de la
  hauteur de la barre d'état (−53 une fois, +56 une autre), alors que rien n'a défilé. Ce décalage n'est donc suivi que quand un champ
  qui prend le clavier a le FOCUS (le clavier est la seule raison pour laquelle la zone visible diffère de la page ; un élément à
  `inputmode="none"`, comme le puits de `pg-text-input.js` armé, n'en est pas un) ; sans lui le corps reste à `position: fixed`
  plein cadre. Confirmé sur l'iPhone de l'utilisateur (`#/perf` affiche la zone sûre rapportée, « safe area reported »). **Décision de
  l'utilisateur, sans défaut observé** : le kiosque (`play.html`) n'a AUCUNE marge `env(safe-area-inset-*)`, le programme remplit tout
  l'écran, sous l'encoche et la barre d'accueil ; `run.html` n'en a plus non plus (l'utilisateur a constaté, sur un iPhone en paysage, des bandes inutilisées à gauche, à droite et en bas : la barre d'outils seule reste au-dessus du programme) ; **décision de l'utilisateur : la zone d'affichage est donnée en entier, et c'est le PROGRAMME qui tient compte des bords arrondis** : l'hôte mesure jusqu'où les `env(safe-area-inset-*)` pénètrent dans le panneau (`safeInsets`, `lib/pg-run.js`, publié dans `window.__ollinSafe`) et le module `window` les rend en `window.safeTop/Right/Bottom/Left` (`window_set_safe`, relu à chaque redimensionnement de la zone) ; les exemples gardent leurs touches hors de ces marges (`safeBottom()`… de `lib/area.ol`). ⚠ Rogner le panneau en CSS (une marge en portrait) a été essayé puis RETIRÉ : l'utilisateur veut le fond sur toute la zone. Mesuré au navigateur par `Emulation.setSafeAreaInsetsOverride` (CDP) ; non vérifié sur un vrai iPhone).
  ⚠ **Après une rotation portrait → paysage → portrait, iOS laisse la page DÉFILÉE de la hauteur de la barre d'état** (mesuré par un
  journal de la mise en page et des touchers, retiré depuis : `scrollY` 53, canvas à −5 au lieu de 48) alors que le corps est en `position: fixed; overflow: hidden` : l'image
  est peinte à un endroit et les contacts lus à un autre (« je clique au-dessus du bouton et il s'active »), dans `run` comme dans `play`.
  `keepPageAtTop` (`lib/pg-viewport.js`) remet le défilement à zéro à chaque `scroll`/`resize`/rotation puis à 100, 300, 700 et 1200 ms, sauf
  quand un champ qui ouvre un clavier a le focus. Confirmé sur l'iPhone de l'utilisateur, dans `run` et dans `play` : un toucher tombe sur le bouton visé après portrait → paysage → portrait.
  Le saut bref du canvas pendant la rotation (la fenêtre annoncée à 812 px de haut pendant ~0,1 s, puis 759) est un état transitoire d'iOS, non corrigé.
  Pistes fausses, à ne pas refaire : réserver la place selon l'ÉTAT (mode d'affichage, plein écran
  deviné par des seuils) — chaque version corrigeait un cas en cassant l'autre, parce que l'état ne
  dit rien de la disposition choisie par Safari ; et ne rien réserver du tout, ce qui laissait les
  barres se superposer au lancement. Leçon de méthode : sur une plateforme hors d'atteinte, faire
  AFFICHER les chiffres par l'application (d'où le relevé de `#/perf`) au lieu de raisonner sur des
  chiffres supposés.
  Le `viewport` PAR DÉFAUT (accueil, tutoriel, playground, perf) n'a **pas** `viewport-fit=cover` : les
  `env(safe-area-inset-*)` y valent donc zéro, ce qui laisse iOS poser la page dans la zone sûre. Le changer
  déplacerait la mise en page d'iOS et ne se fera pas sans un appareil pour le vérifier. Seules `run` et `play` l'ajoutent.
- `docs/app.js` — **routeur** par hash. `#/<vue>[/<ancre>]` change de vue ; `#<ancre>` (sans `/`) = ancre interne de la vue courante (défilement, pas de re-montage). `ctx.anchor` = sous-chemin après la vue (ancre du tutoriel, ou paramètre de vue). Charge le runtime **WASM une seule fois** (`getOllin`, instance partagée) et déplace le canvas partagé dans la vue active.
- **Catalogue des exemples, classé par groupes** : `docs/samples/index.json` porte un champ
  `group` par entrée, et **l'ordre des groupes est celui de leur première apparition** — pas de
  seconde liste à tenir en accord. Le menu Projet ouvre le groupe en **sous-menu volant** (à côté
  de la ligne, comme un menu desktop) ; il **retombe** sur le remplacement du panneau, avec flèche
  de retour, quand la fenêtre est trop étroite pour un second panneau. `fillExampleGroup` construit
  la liste pour les deux chemins.
  ⚠ Le panneau volant est un **frère** de `#project-menu`, en `position: fixed` : `#project-menu`
  porte `overflow-y: auto`, et une boîte dont un axe n'est pas `visible` rogne aussi l'autre, si
  bien qu'un enfant serait coupé au bord du menu. Étant `fixed`, il ne suit pas le défilement du
  menu → replacé (ou fermé) sur l'événement `scroll` du parent. Il n'est essayé qu'à DROITE :
  le menu pendant d'un bouton à l'extrémité gauche de la barre, si la droite manque de place la
  gauche en manque davantage — un renversement serait une branche jamais exécutée (vérifié).
  `tests/check_samples.sh` garde le catalogue : fichier listé existant, `.ol` du dossier tous
  listés hors les trois bibliothèques d'import, groupes contigus.
  Chaque entrée porte une `description` (obligatoire : une phrase) et, si l'exemple prend des
  entrées, des `controls` : l'application les montre en infobulle (tuile de l'écran principal,
  menu d'exemples) et sur l'écran de lancement du mode kiosque, et `check_samples.sh` les garde.
- **Exemples en lecture directe** : `#/playground/sample/<fichier>` (et `#/run/sample/<fichier>`) ouvre un exemple `docs/samples/<fichier>` **depuis le dépôt, sans copie ni persistance** (re-`fetch` frais à chaque chargement → un refresh reprend la version du dépôt). Édition libre non enregistrée ; bouton « Créer un projet » pour forker dans IndexedDB. Les projets utilisateur (IndexedDB) restent le mode par défaut.
- **Mode kiosque (`#/play/sample/<fichier>`, vue `play`)** : un exemple du DÉPÔT, plein écran, sans barre ni
  lien, sans moyen d'aller ailleurs. **Décisions de l'utilisateur** : exemples seulement (jamais un projet
  utilisateur) ; quitter le plein écran ramène à l'écran de lancement (« gate ») avec le programme EN PAUSE
  (`clockBreak` avant la reprise, sinon l'animation saute de la durée de la pause) ; le bouton Retour est
  neutralisé ; pour l'iPhone, un CONSEIL affiché (« Add to Home Screen »), pas de manifeste dynamique par
  application. Le verrou de navigation est dans `app.js` (`kioskHash` : `route()` rétablit le hash et rend la
  main), et les vues sans barre se DÉCLARENT dans `ROUTES` (`transient` : jamais retenue comme dernière
  vue, adresse explicite respectée, pas de bandeau de déploiement ; `lock` : le verrou, armé AVANT l'init de la vue — sinon un changement d'adresse pendant
  qu'elle démarre la rend caduque après qu'elle a réécrit le manifeste — et levé si la vue échoue ;
  `viewport` aussi) au lieu d'un test par site ; Retour = un `pushState` renouvelé à chaque `popstate` (même URL, donc pas de `hashchange`). Le
  programme ne part que sur le TOUCHER du gate : l'API Fullscreen, l'audio et les capteurs iOS exigent un
  geste, et `requestFullscreen` est demandé de façon synchrone dans ce clic. `launchProgram`
  (`lib/pg-run.js`) est partagé avec la vue `run`, pour que les deux ne divergent pas.
  ⚠ **Ce qu'aucune page ne peut faire** : empêcher Échap de quitter le plein écran (seul Chrome de bureau
  tient la touche, `navigator.keyboard.lock`), couper le sélecteur d'applications du système, fermer
  l'onglet ; l'iPhone n'a AUCUNE API Fullscreen. Sortir du kiosque demande de charger une autre adresse.
  Vérifié au navigateur (Chromium) : gate, entrée en plein écran, hash refusé, deux Retour sans effet,
  gate au retour de plein écran, erreurs. **Non vérifié sur un vrai Safari/iPhone.**
  **Installable comme application à part entière** (décision de l'utilisateur, après « conseil seulement ») :
  `play.js` remplace le manifeste du site par un manifeste BLOB propre à l'exemple (nom, icône du
  catalogue dont la taille est LUE sur l'image, `start_url` = l'adresse du kiosque, `display: fullscreen`),
  et pose le titre, l'`apple-touch-icon` et `apple-mobile-web-app-title` — Safari lit tout cela à
  « Ajouter à l'écran d'accueil ». ⚠ **L'`id` du manifeste porte l'exemple (`?app=<fichier>`)** : le
  fragment d'une `start_url` est écarté de l'identité, donc sans lui deux exemples installés depuis le
  même site seraient UNE seule application. Chromium rend `getInstallabilityErrors` vide pour ce
  manifeste blob. Le bouton « Install as an app » du gate n'apparaît que si le navigateur a proposé
  `beforeinstallprompt` (Chrome, Edge, Android) : `app.js` garde l'événement dans `window.__installPrompt`
  car il peut arriver avant la vue, et `applyIdentity` l'oublie à chaque changement de manifeste — un
  événement obtenu contre l'ANCIEN manifeste installerait le site, pas l'exemple. ⚠ **Non vérifié :**
  Chromium headless n'émet jamais `beforeinstallprompt` (le bouton est testé avec un faux événement), donc
  ni la réémission réelle après le changement de manifeste, ni l'installation sur Android, ni la lecture
  d'un manifeste blob par Safari ne sont mesurées.
- `docs/views/<vue>.html` + `docs/views/<vue>.js` — chaque vue = un fragment (CSS + markup, `<style>` actif seulement monté) + un module `export function init(ctx) → cleanup()`. `ctx = { root, getOllin, hardReload, navigate }`. Vues : `home`, `tutorial`, `playground`, `run`, `perf`.
- **Écran principal (vue `home`)** : une grille de tuiles — « My projects » d'abord (le magasin
  IndexedDB du playground, du plus récent au plus ancien), puis un thème par groupe du catalogue des
  exemples, dans l'ordre de leur première apparition. Une tuile LANCE le programme dans la vue
  plein écran `run` (**décision de l'utilisateur**) : un projet par `setActiveId` puis `#/run`, un exemple en lecture
  directe par `#/run/sample/<fichier>`. L'éditeur est à un clic de là, par le lien « Back to the editor » de la barre.
  **Décision de l'utilisateur : un lancement rouvre la DERNIÈRE vue visitée**, l'écran principal n'étant la
  vue par défaut que pour un premier lancement ou une adresse inconnue — le logo « Ollin » de chaque vue y ramène
  (le tutoriel n'a plus de bouton « Home » : l'utilisateur l'a fait retirer). Le catalogue se lit par `lib/pg-samples.js`, partagé avec
  le menu « Open an example » du playground.
  **Chaque section se plie et se déplie** par son en-tête (décision de l'utilisateur, parmi trois pistes dont les
  « dossiers » à la Codea, écartés) ; les sections repliées sont retenues dans `localStorage`
  (`ollin-home-folded`, par TITRE), de sorte que l'écran se retrouve comme on l'a laissé.
  ⚠ `home.js` appelle `Store.init()`, donc **un navigateur vierge y voit un projet « Untitled »** : c'est
  la migration du magasin, la même qu'à l'ouverture du playground, pas un défaut de la vue.
  **Les icônes** : le champ facultatif `icon` d'une entrée de `samples/index.json` nomme un PNG de
  `samples/icons/` ; sans lui — ou si l'image ne se charge pas — la vue dessine une tuile engendrée
  (couleur tirée du nom, initiales ; chaque couleur a son contraste mesuré dans `home.js`, à refaire
  pour toute couleur ajoutée). Les PNG sont produits par `tools/gen_sample_icons.js`, **à la main**, en
  lançant chaque exemple dans la vue `run` sous Chromium : `NODE_PATH=$(npm root -g) node
  tools/gen_sample_icons.js [fichier.ol …]`. ⚠ **Rien ne détecte qu'une vignette a vieilli** : le
  garde-fou (`check_samples.sh`) ne vérifie que l'existence, le format PNG et le poids (≤ 200 Ko) d'une
  icône citée, et l'absence de PNG orphelin. Le script coupe le compteur mémoire / images par seconde par le réglage de
  l'hôte (`window.__ollinModule.setStatsVisible(false)`) — décision de l'utilisateur : ne pas rogner la
  capture pour l'écarter — et écarte les exemples sans canvas, en erreur ou à image plate ; `NO_ICON` y liste ceux qui dessinent mais dont l'image ne sert à rien (la webcam).
- **Vignette d'un projet** (`project.thumbnail`, un JPEG de 256 px en data URL, `lib/pg-thumb.js`) : c'est
  l'image de sa tuile sur l'écran principal, **locale** — la synchronisation GitHub ne pousse que
  `files` et `resources`. **Décision de l'utilisateur, trois règles dans cet ordre** : un projet qui a une
  vignette la garde ; sans vignette, une capture est prise toute seule quelques secondes après le début d'un
  lancement graphique, **toujours, quoi que l'image montre** (3 s ; un second essai à 5 s seulement si
  le moteur n'a rendu AUCUNE image) ; et une capture demandée par le bouton « Capture » de la vue plein
  écran REMPLACE la vignette. Jamais pour un exemple lu depuis le dépôt (pas de projet où la ranger),
  jamais pour un programme sans canvas.
  ⚠ **Aucun jugement sur le contenu de l'image (décision de l'utilisateur).** Un test « image vide »
  (luminosité, comptage de pixels) a été essayé puis RETIRÉ : il rejetait des dessins de traits pâles, et
  l'utilisateur n'en veut pas — une capture se déclenche de toute façon. La réduction se fait PAR MOITIÉS
  (un seul `drawImage` depuis très haut ne regarde que 2 × 2 pixels et perd les traits fins).
  ⚠ **Le résultat de chaque essai s'affiche par `showNotice` (un message fixe au pied de l'écran), PAS dans
  la ligne d'état de la barre** : `#status` est masqué sous 640 px de large, donc sur un téléphone aucun
  message n'était lisible — c'est ce qui faisait croire que rien ne se déclenchait. Reproduit au
  navigateur (390 px) : « taking the thumbnail… » puis « thumbnail saved ».
  ⚠ **Deux pièges d'écriture.** `saveProject` réécrit l'enregistrement ENTIER à partir de l'objet que
  l'éditeur tient : la vignette est donc posée aussi sur cet objet (`proj.thumbnail = url`), sinon la
  sauvegarde suivante l'effacerait (vérifié : elle survit à une modification du code). Et
  `Store.setThumbnail` lit puis écrit dans UNE transaction, et ne touche ni à `updatedAt` (lancer un
  programme n'est pas une édition, l'écran principal trie par éditions), ni au manifeste, ni au drapeau
  de synchronisation.
- **Aperçu d'une ressource (vue `playground`)** : cliquer une ressource du rail l'affiche **à la place de l'éditeur** — `#res-view`, frère de `#editor-wrap` dans `#editor-main`, l'un masquant l'autre. Une image est rendue sur un damier (sinon un fond transparent se confondrait avec le panneau) avec ses dimensions et son poids ; tout autre format n'a qu'une fiche d'information. `currentRes` (nom, ou `null` = on édite) sert aussi aux deux rails pour la ligne active, si bien qu'un seul élément paraît sélectionné. Ouvrir un script, re-cliquer la ressource affichée ou la supprimer ramène à l'éditeur.
- **Capture d'écran (mode plein écran, vue `run`)** : le bouton « Capture » range un PNG dans les **ressources du projet actif** (`project.resources[nom] = {b64, ext}`), puis le déclare au moteur (`preloadImage`) → utilisable aussitôt par `image.load(nom)`. L'image vient du MOTEUR, en deux temps (`requestCapture` / `takeCapture`, bindings de `wasm_main.cpp`) : elle ne peut être lue qu'en **fin de frame**, et `canvas.toDataURL` rendrait une image vide (le contexte WebGL n'a pas `preserveDrawingBuffer`). En pause, la vue reprend la boucle le temps d'une frame.
  ⚠ **La lecture se fait à la taille PHYSIQUE du canvas (`s_physW` × `s_physH`), jamais par `LoadImageFromScreen`** :
  celui-ci utilise la taille de rendu de raylib, qui est la taille LOGIQUE. Sur un écran dense
  (`devicePixelRatio` 2 ou 3, tout téléphone), la capture ne contenait que le coin bas-gauche, soit 1/4 ou 1/9 du
  dessin — d'où des vignettes qui ne montraient qu'un petit morceau de la fenêtre. Invisible à densité 1, donc au
  harnais par défaut : tester avec `deviceScaleFactor: 2` et `3`. Mesuré : cadre aux quatre bords et point central
  de même taille aux trois densités. **Il n'y a qu'UNE lecture de l'écran** : `flush_pending_screenshot` lit une
  fois, encode le PNG, puis le range selon la demande — fichier pour `gfx.screenshot` (`SaveFileData`),
  base64 pour la capture de l'hôte. `TakeScreenshot` de raylib a été abandonné : il lit lui aussi la taille
  LOGIQUE, et deux lectures pouvaient diverger. ⚠ Non mesuré au navigateur pour `gfx.screenshot` (le
  fichier y reste dans le système de fichiers en mémoire, que le moteur n'exporte pas) : garanti par construction. Un exemple lu depuis le dépôt n'a pas de projet où ranger l'image → message explicite.
- `docs/playground.html` / `docs/run.html` — **redirections** vers `index.html#/playground` / `#/run` (anciens liens). La source unique est `docs/views/`.
- **Toute écriture GitHub passe par `commitOnBranch` (`lib/pg-github.js`), qui se REJOUE sur la
  nouvelle tête.** Lire la référence puis la faire avancer n'est pas atomique : si la branche a
  bougé entre les deux, GitHub répond `422 — Update is not a fast forward` (constaté par
  l'utilisateur). La séquence entière est refaite, lecture de la référence comprise, jusqu'à trois
  fois — le rappel qui construit l'arbre est rappelé à chaque tentative, sans quoi un envoi rejoué
  ressusciterait les fichiers qu'un autre commit venait de retirer. Les blobs, eux, sont créés
  UNE fois en dehors de la boucle : ils ne dépendent pas de la tête (vérifié : deux blobs envoyés
  malgré trois tentatives). Rejouer est sûr des deux côtés — un envoi écrit l'état local, que le
  modèle de synchronisation tient pour la vérité, et une suppression met des chemins à `null`,
  ce qui est idempotent.
- **Supprimer un projet synchronisé supprime AUSSI son dossier GitHub**, la case étant cochée par
  défaut (`renderMenuDelete`, `GH.deleteRemoteProject`). Laisser la copie distante n'était pas une
  décision mais un oubli, et il avait deux effets : le projet réapparaissait sous « Remote » dans
  le menu d'ouverture, et son nom restait pris, la recherche de nom libre lisant aussi la liste
  distante. La suppression distante passe AVANT la locale : si elle échoue, le projet reste entier
  des deux côtés plutôt que de perdre sa copie locale en laissant un dossier orphelin. Décocher
  garde la copie GitHub (libérer la place locale sans perdre la sauvegarde).
- ⚠ **Les modules de `docs/lib/` ne s'importent JAMAIS statiquement entre eux** : chaque vue les charge par `import(…?v=<version>)` pour qu'un nouveau déploiement ne soit jamais servi depuis un cache, et un `import` statique entre deux d'entre eux chargerait une copie sans cette version. C'est pourquoi le nom du manifeste (`MANIFEST`) est écrit dans trois modules (`pg-store.js`, `pg-run.js`, `pg-github.js`) : `tests/check_manifest_name.sh` vérifie qu'ils s'accordent, faute de pouvoir le partager.
- Modules partagés, dans **`docs/lib/`** : `cm-lang.js` (langage CM6 Ollin), `cm-shared.js` (affichage CM), `pg-store.js` (projets IndexedDB), `pg-github.js`, `pg-run.js` (exécution/nav), `pg-format.js` (formateur), `pg-samples.js` (le catalogue des exemples), `pg-thumb.js` (la vignette d'un projet). Les feuilles de style communes sont dans `docs/css/`, les icônes dans `docs/icons/` — la racine de `docs/` ne porte plus que le shell, le routeur, les deux redirections, le manifeste et la grammaire.

**Formateur (`lib/pg-format.js`)** : réindentation ligne par ligne, sans AST. Deux règles à
retenir avant d'y toucher — une ligne qui ouvre à la fois un bloc et un délimiteur
(`f(x, func()`) ne vaut qu'**un** niveau (le bloc « absorbe » les délimiteurs de sa ligne
d'ouverture), et les crochets ne sont comptés que sur les lignes **sans `;`**, un range
(`[a;b[`) pouvant fermer avec `[`. Tout mot-clé ouvrant un bloc doit figurer dans
`OPENERS` : `enum` y manquait depuis son ajout au langage.

**Contraste (règle permanente)** : la palette des vues est tenue à des seuils mesurés, pas à
l'œil. Texte courant ≥ 7:1, texte atténué et libellé de bouton ≥ 4,5:1 sur **chacun** des trois
fonds (`--bg`, `--surface`, `--surface2`), contour d'un élément interactif ≥ 3:1. D'où **deux**
jetons de trait, à ne pas confondre : `--border` ne fait que séparer des zones (décoratif, ~1,6:1)
tandis que `--border-strong` identifie un bouton, un champ ou un sélecteur — les fondre rendait un
bouton indiscernable de son fond (1,3:1, constaté). Un fond accentué porte l'encre SOMBRE
(`--accent-ink`) : l'accent étant clair pour ressortir du fond, du blanc dessus ne donnait que
2,4:1. Toute nouvelle couleur se vérifie par le calcul WCAG avant d'être posée.

**Règle** : `init(ctx)` doit retourner un `cleanup()` qui retire tout écouteur **global** (window/document) et met la boucle raylib en pause — sinon fuite/boucle fantôme au changement de vue.

## Syntaxe

> **La syntaxe et la sémantique du langage sont décrites dans [`docs/grammar.ebnf`](docs/grammar.ebnf).**
> CLAUDE.md ne documente **pas** la syntaxe — il décrit l'architecture et l'implémentation (opcodes, registres, structures internes). Pour toute question sur la forme du langage, lire la grammaire.

Le tableau ci-dessous répartit la **charge d'entretien** : qui tient la plume sur
quel fichier au quotidien. Ce n'est **pas** une frontière de propriété — tout le
dépôt appartient à l'utilisateur. Corollaire : quand une modification rend une
ligne obsolète dans un fichier « à l'utilisateur » (une signature documentée dans
un commentaire, par exemple), c'est à Claude de la corriger, sans s'en abstenir au
prétexte de cette colonne.


| Fichier | Maintenu par | Rôle |
|---|---|---|
| `tests/syntax.ol` | Claude | **la FORME** : toute construction du langage y figure, avec l'assertion minimale qui montre qu'elle s'écrit et fonctionne |
| `tests/regressions/` | Claude | **le COMPORTEMENT** : sémantique fine, cas limites, combinaisons et pièges d'implémentation (variable par itération, registres recyclés sous une upvalue ouverte, descente d'arbre manquante, réentrance…). **Deux dossiers, un fichier par domaine** : `language/` suit `grammar.ebnf` (`functions.ol`, `classes.ol`, `scopes.ol`, `errors.ol`, `control.ol`…), `modules/` suit `src/modules/` (`string.ol`, `math.ol`, `tween.ol`, `color.ol`, `array.ol`…). `run.sh` les trouve sans liste : un test va dans le fichier de son domaine, un module neuf est un fichier neuf dans `modules/` |
| `tests/test_errors.sh` | Claude | **l'ÉCHEC** : tout ce que le moteur doit REFUSER, et le message qu'il rend |
| `tests/check_api_coverage.sh` | Claude | **garde-fou de couverture de l'API** : chaque fonction qu'un module expose aux scripts doit être NOMMÉE par un test (`.nom` ou `nom(`). Compare des noms, n'exécute rien ; les modules qui exigent un écran ou un périphérique (gfx, image, webcam, mouse, keyboard) en sont exclus, `gfx` y étant nil. Le pourquoi et les limites sont en tête du script |
| `tests/check_grammar_coverage.sh` | Claude | **garde-fou de couverture** : chaque règle de `grammar.ebnf` doit être citée par une étiquette `## [grammar: …]` de `syntax.ol` |
| `tests/check_html.sh` | Claude | **garde-fou de balisage** : les fragments de `docs/views/` et le shell doivent être correctement imbriqués — une balise non fermée ne cassait aucun test, le navigateur réparant l'arbre en silence (constaté : les deux `</div>` du rail écrasés par une passe d'édition, la liste des fichiers et tout « Resources » se retrouvant DANS l'en-tête « Files ») |
| `tests/check_func_limit.sh` | Claude | **garde-fou du plafond de fonctions** : un programme de N fonctions est ENGENDRÉ par le script, car le plafond lui-même interdit d'en committer un — et chacune doit être appelable PAR SON NOM, la dernière comprise. Rien du plafond n'y est écrit : il est cherché (doublement puis bissection), donc la garde survit à son déplacement. ⚠ Une boucle de closures ne l'exerce PAS (un `func` du texte = un proto, et une closure s'appelle par `CALL_DYN`) |
| `tests/check_dump.sh` | Claude | **garde-fou du désassembleur** : `ollin --dump` doit lire chaque script de la suite du langage, et CHAQUE opcode de `OLLIN_OPCODES` doit apparaître dans ces dumps — un opcode que le compilateur n'émet plus, ou qu'aucun test n'exerce, y est signalé. Vérifie aussi, sur un petit programme, ce que disent les annotations (constante, globale, fonction, méthode, table de `switch`) et que le programme n'est pas exécuté |
| `tests/check_data_persistence.sh` | Claude | **garde-fou de la persistance de `data`** : ce qu'un lancement écrit, le suivant doit le relire (chaînes à caractères spéciaux, flottants, deux portées) ; le chargement du fichier précède le script, aucun script ne peut donc le tester seul. `HOME` est détourné vers un dossier jetable |
| `tests/check_const_operands.sh` | Claude | **garde-fou du repli des opérandes constants** : au-delà de 65 535 constantes, un littéral à droite d'un opérateur retombe sur `LOAD_K` + l'opcode générique — programme ENGENDRÉ, le plafond étant la largeur d'un champ |
| `tests/check_class_name_limit.sh` | Claude | **garde-fou du plafond de noms de classes** : le nom d'une classe est un id de 16 bits d'un registre (`map.cpp`), donc un programme n'a qu'un nombre limité de noms DIFFÉRENTS ; un programme ENGENDRÉ de 70 000 classes est refusé (le plafond est LU dans le message), puis un autre juste en dessous (les classes natives prennent quelques noms d'avance) compile |
| `tests/check_upval_limit.sh` | Claude | **garde-fou du plafond d'upvalues** : une fonction capture 65 535 variables au plus ; un programme ENGENDRÉ en répartit 2 × 60 000 sur deux fonctions englobantes (refusé : le plafond est LU dans le message), puis juste en dessous (compile). Les fonctions ne sont jamais appelées : la pile de registres de la VM est un autre plafond |
| `tests/check_unit.sh` | Claude | **garde-fou des tests unitaires C++** : `tests/unit/*.cpp` (cible CMake `unit_tests`, exclue du build par défaut) vérifie les unités qu'aucun script ne peut exercer seul — les règles de chemins (`paths.cpp`, appelées avec le dossier du programme qu'un test sans écran ne pose jamais) et le registre de sources (rempli par le playground). Le garde construit dans le dossier du binaire testé : en couverture il est donc instrumenté, et `tools/coverage.sh` FUSIONNE les rapports d'un même source compilé dans deux binaires (une ligne compte dès qu'UN binaire l'a exécutée). Mutations vérifiées : retirer le test `..` de `path_normalise` ou inverser celui du dossier de programme fait échouer le garde |
| `tests/check_samples.sh` | Claude | **garde-fou du catalogue** : `docs/samples/index.json` est le seul lien entre le menu du playground et les fichiers — un renommage y laissait une entrée morte que RIEN ne détectait, la panne n'apparaissant qu'à l'ouverture du menu dans le navigateur. Refuse aussi une fonction déclarée avec des paramètres DIFFÉRENTS dans un exemple et dans un fichier qu'il importe : les imports étant aplatis, la dernière déclaration remplace l'autre pour les deux, et les appels de l'autre échouent à l'exécution (le menu du Vectrex : son `inRect` à six paramètres écrasait celui de `lib/area.ol`, d'où « expected number, got map » au toucher d'une ligne) |
| `tests/check_trace_source.sh` | Claude | **garde-fou des animations « lexer » et « parser »** : un `lexer.cpp` ou un `parser.cpp` modifié ne doit pas laisser l'animation allumer une mauvaise ligne ou couper un mot-clé en silence (le détail est en tête du script) |
| `docs/grammar.ebnf` | Claude | **grammaire formelle = référence de la syntaxe du langage** (dérivée de `syntax.ol`) |
| `docs/views/tutorial.html` | Claude | tutoriel HTML (vue de la web app monopage) |
| `docs/views/perf.html` + `perf.js` | Claude | vue `#/perf` : rapport de performances du moteur — le TRAVAIL (`docs/data/icount-history.json`, série historique) et le TEMPS (`docs/data/bench-snapshot.json`, relevé unique), plus la section « This window » : tout ce que la page sait de sa fenêtre, seule preuve exploitable quand la mise en page est fausse sur une machine hors d'atteinte |
| `tools/ollin-vscode/` | Claude | extension VS Code (colorisation) |

**Règle** : toute évolution de la syntaxe doit mettre à jour simultanément `grammar.ebnf` (référence), `tests/syntax.ol` (qui doit EXERCER la forme nouvelle, pas seulement la mentionner), `docs/views/tutorial.html` et `tools/ollin-vscode/`. **Répartition des tests, sans recouvrement** : la FORME dans `tests/syntax.ol` (une construction du langage y figure toujours — une forme couverte seulement ailleurs est un manque), le COMPORTEMENT dans `tests/regressions/` (sémantique fine, cas limites, ce qui a déjà été cassé), l'ÉCHEC dans `tests/test_errors.sh` (ce qui doit être refusé, et avec quel message) — un échec RATTRAPÉ par `try`/`catch` reste du comportement, `test_errors.sh` ne sait vérifier qu'un message rendu sur la sortie d'erreur. Un test de sémantique qui n'exhibe aucune forme nouvelle n'a rien à faire dans `syntax.ol`. **La couverture est vérifiée par `tests/check_grammar_coverage.sh`** (dans `run.sh`) : chaque section de `syntax.ol` porte une étiquette `## [grammar: forStmt, rangeLit]` citant les règles qu'elle exerce, et le script échoue si une règle de `grammar.ebnf` n'est citée nulle part — ou si une étiquette cite un nom qui n'existe pas. Il compare des NOMS, il ne lit pas le code : l'étiquette engage celui qui la pose. Ajouter une règle à la grammaire oblige donc à écrire son test. CLAUDE.md n'est mis à jour que si l'implémentation (opcodes, stratégie de compilation, structures) change.

**Règle (permanente) : exécuter `bash tests/run.sh` avant CHAQUE commit, sans exception.**
Pas seulement après une évolution du moteur (VM, compilateur, modules natifs) : aussi pour un
exemple `.ol`, la web app, un commentaire, la documentation. La suite couvre `syntax.ol`,
`tests/regressions/`, `test_errors.sh` et `check_naming.sh`, et dure quelques secondes — juger au
cas par cas qu'un changement « ne peut rien casser » est un pari qui coûte plus cher qu'elle.
Un commit ne part que sur un « ALL GREEN ».

**Tenu par git, pas par la mémoire** : `tools/git-hooks/pre-commit` (versionné) recompile
`build/ollin` puis lance la suite, et refuse le commit si l'un des deux échoue. Il est branché
par `core.hooksPath` au démarrage de session (`.claude/hooks/session-start.sh`) — `.git/hooks`
n'étant pas versionné, il disparaîtrait à chaque conteneur neuf. La recompilation est
essentielle : sans elle, une modification C++ non compilée serait validée par l'ANCIEN binaire.
`git commit --no-verify` le contourne, à réserver aux cas où la suite ne peut pas tourner.

**Tests des exemples** : un exemple qui porte de la logique isolable (règles, générateur, tirage…) a son
test À CÔTÉ de son script — `<nom>_test.ol` (`sudoku_test.ol`, `texts_test.ol`) —, les aides partagées en
`<nom>_testlib.ol` (dans `docs/samples/lib/` quand plusieurs dossiers les partagent) — et non dans `tests/`,
où le suffixe `_test.ol` désigne des fixtures du moteur. `bash tests/samples.sh` les TROUVE et les lance en
parallèle ; `tests/run.sh` ne les lance pas : seul le hook `pre-commit` le fait, par `samples.sh --affected`
(la règle « quels tests un changement peut casser » est dans `samples.sh`, pas dans le hook). Ce ne sont pas
des exemples : `check_samples.sh` les écarte du catalogue, exige que chaque test importe un fichier de son
dossier et que chaque aide soit importée par un test, et signale en simple NOTE les exemples sans test.
L'application web ne les charge jamais — un exemple est son fichier d'entrée et ce qu'il importe, et rien
n'importe un test — mais GitHub Pages les sert, comme tout `docs/`. Un test de LANGAGE reste dans `syntax.ol`,
`tests/regressions/` ou `test_errors.sh`.

**Couverture** (la commande `/cover` lance le script, rend le tableau de synthèse langage + modules et lit le rapport) : `bash tools/coverage.sh` compile le moteur avec `--coverage` dans `build-cov/` (ignoré), lance
`tests/run.sh` et `tests/samples.sh` avec ce binaire, et imprime le pourcentage de lignes de chaque fichier
`src/**/*.cpp`, le moins couvert en premier. `--check` échoue si le total passe sous `tools/coverage-floor`
(un demi-point sous le dernier relevé), `--floor` enregistre le relevé courant : à refaire quand la couverture
monte durablement. Hors de `run.sh` : la compilation instrumentée prend une minute et demie au premier passage.
Dernier relevé : **97,6 %** des lignes (lexer 100 %, parser 100 %, compilateur 99 %, VM 96 %). Une accolade fermante seule marquée `=====` par gcov (le nettoyage d'une fonction dont les locales se détruisent sur un `bad_alloc`) n'est PAS comptée — aucun script ne fait échouer une allocation ; un relevé d'avant ce choix n'est pas comparable. ⚠ **Ne marquer que l'accolade** : gcov met aussi `=====` du code ordinaire d'un gestionnaire computed-goto que rien n'exécute (modulo flottant, `throw` d'opérande non entier…), et les écarter de tout le fichier cachait 39 lignes de `vm.cpp` qui n'avaient aucun test. Deux binaires instrumentés alimentent le relevé et leurs compteurs sont FUSIONNÉS (une ligne compte dès qu'UN des
deux l'a exécutée) : le build HEADLESS, où les modules graphiques ne sont que des stubs, et `build-cov-gfx/` (raylib,
`COVERAGE=1 bash tools/native-gfx.sh`) qui lance `tests/run_gfx.sh` sous Xvfb — c'est lui qui atteint les lignes de
`vm.cpp` propres à une session graphique (le lancement de `gfx.run`, `set_global` à chaque image) ; le canvas implicite et les rappels de `mouse`/`keyboard` n'y ont encore aucun test. Les sources
que SEUL ce second build compile (`gfx`, `image`, `ui`, `touch`, `audio`…) sont listées à part sous « Display » et
restent **HORS du total et du plancher** : quelques tests Xvfb les couvrent à 20 %, et les y mettre ferait tomber le
chiffre sous le plancher. Sans Xvfb ou sans source raylib le script le dit et ne mesure que le headless. Un relevé
d'avant ce second binaire n'est pas comparable (la VM gagnait 1,4 point à elle seule). Les
en-têtes sont exclus, leur code en ligne étant compté par unité de compilation. La mesure trouve ce que la
garde de grammaire ne peut pas voir — elle compare des NOMS de règles : le visiteur des comparaisons chaînées
n'était exécuté par aucun test. Le rechargement du fichier de `data` ne se teste qu'avec deux processus : c'est `tests/check_data_persistence.sh`.
Une ligne exécutée n'est pas une ligne vérifiée : seule une mutation (casser la ligne, voir la suite échouer)
le prouve.

## Versionning

- Branche unique : **`main`** — tout le développement se fait directement sur main
- **Committer après chaque fonctionnalité complète** (feature atomique = 1 commit)
- **Ne jamais mettre Co-Authored-By dans les commits- pas de référence à Claude dans l'historique git par exemple
- Pusher sur `origin/main` après chaque commit
- `git restore <fichier>` pour annuler une modification non commitée, mais uniquement si tu respectes correctement les règles précédentes

**Toujours TOUT repousser sur `main`.** Si une consigne d'outillage/harness impose
de travailler sur une branche dédiée (ex. `claude/...`), reporter quand même le
résultat final sur `main` (merge/fast-forward + push `origin/main`). Le cas « branche
exceptionnelle » ne dispense jamais de livrer sur `main`.

## Règle computed-goto (vm.cpp)

La VM utilise le **computed-goto dispatch** (`goto *dt[op]`) pour la performance (+15-25% vs switch).  
L'extension GNU employée s'appelle « labels comme valeurs » : `&&etiquette` donne l'adresse d'une étiquette (interdit en C++ standard) et `goto *ptr` saute vers une adresse calculée. Chaque opcode a ainsi **son propre** saut indirect, que le prédicteur de branchement apprend à anticiper, au lieu du saut unique d'un `switch`. Corollaire : tous les gestionnaires vivant dans une seule fonction, la disposition du code machine influe sur les mesures (cf. « Commande perf »). Disponible avec GCC comme avec Clang, donc **aussi en wasm** (emcc = Clang).  
gcc/clang sont **stricts** : toute variable avec destructeur non-trivial (`Value`, `std::vector`, `std::unique_ptr`…) doit être dans un bloc `{}` qui se ferme **avant** `NEXT()`.  
Le fallback switch MSVC a été supprimé — seuls GCC et Clang sont supportés.

⚠ **Le compilateur change la VM plus que bien des optimisations, et GCC est nettement devant (mesuré le 20/12/2026, même
source, `Release`).** Le conteneur a GCC 13 (défaut), GCC 15, Clang 18 et Clang 20 (installés par le hook ; `CXX=g++-15` ou
`clang++-20` pour une mesure). Contre GCC 13, en temps (tourniquet, minimum de 7 tours) : GCC 15 entre −6,5 % et +2,8 %,
donc équivalent ; Clang 20 `fib` +29,7 %, `calls` +25,2 %, `objects` +25,9 %, `array` +18,1 %, `loop` +8,1 % ; Clang 18
pire encore (`fib` +39,9 %). En instructions, Clang 20 fait `fib` +25,2 %. Les options `-fira-region=one` et
`-maccumulate-outgoing-args` sont propres à GCC, et une partie de l'écart vient sans doute de là : non vérifié. Deux causes
sont MESURÉES (callgrind sur `fib`) et corrigées : Clang laissait `vector<Frame>::emplace_back` hors ligne (+28 instructions
par appel, d'où `OLLIN_INLINE_CALL`, vm.h) et empilait sept registres AVANT le test « aucune upvalue ouverte » de
`close_upvals` (+13 par retour, d'où le test en ligne). Effet, en temps : Clang 20 `fib` −11,4 %, `calls` −15,7 % ; GCC 13
`fib` −4,0 %, `calls` −4,6 % ; WASM entre −3,0 % et +1,1 %, donc neutre (le navigateur recompile le module : les décisions
de Clang n'y ont pas ce poids). Sous Clang la boucle prend +3,8 % d'instructions (allocation de registres de `run_goto`).
Après correction, Clang 20 reste derrière GCC 13 : `fib` +19,9 %, `objects` +25,0 %, `array` +22,2 %. Corollaire
pour un essai « musttail » (qui exige Clang pour `preserve_none`) : le comparer à la VM actuelle compilée par GCC, sans quoi
il aurait d'abord à rattraper l'écart du compilateur.

**Règle** : dans chaque handler computed-goto, si des variables non-triviales sont nécessaires, les encapsuler :
```cpp
op_EXEMPLE: {
    {                          // ← bloc interne
        Value v = ...;         // destructeur non-trivial
        call_stack.push_back(...);
        fp_addr = fp.addr;
    }                          // ← v détruite ici
    ip = fp_addr;
    NEXT();                    // ← goto sans variable en portée
}
```

## Commande `perf`

Quand l'utilisateur dit **"perf"**, lancer la commande `/perf` (`.claude/skills/perf/`), qui
enchaîne le TEMPS (`bash bench/bench_all.sh`), le TRAVAIL (`bash bench/icount.sh`), la publication
dans les deux fichiers de `docs/data/` et le commit. Cette section reste la référence de ce que la
commande doit faire ; le skill ne fait que l'exécuter dans l'ordre.

**Publication des résultats (vue `#/perf`)** : les temps vont dans `docs/data/bench-snapshot.json`,
qui est **remplacé** à chaque relevé, jamais complété — un temps ne valant que pour une machine
et un moment, une série historique de temps n'aurait aucun sens (`icount-history.json`, lui,
s'allonge). Le fichier porte donc date, commit, machine, build et nombre d'exécutions, et la vue
les affiche : un relevé sans son contexte serait trompeur. La vue reste valide sans ce fichier
(sa section disparaît).

Les scripts sont dans `bench/` (`.ol`, `.lua`, `.py`, `.java` pour chaque benchmark — **LuaJIT n'a
pas les siens** : il rejoue les mêmes `.lua` que Lua, vérifié compatible faute d'y utiliser une
syntaxe propre à 5.3+). Le tableau affiche : **temps absolu Lua** comme référence, **coefficient
multiplicateur** (xN.NN) pour Ollin, Python, Java et LuaJIT.

Chaque benchmark est lancé **plusieurs fois (défaut 3, `RUNS=N` pour surcharger)** et on garde le **meilleur temps** : un run unique est trop sensible au bruit (contention CPU/cache) et peut afficher un coefficient faussé.

Les cinq langages mesurent le **temps PROCESSEUR**, pas le temps écoulé : `cpuTime()` en Ollin,
`os.clock()` en Lua et en LuaJIT (même API), `time.process_time()` en Python,
`ThreadMXBean.getCurrentThreadCpuTime()` en Java. Ne pas utiliser `time()` dans un benchmark Ollin :
il lit une horloge murale que le système peut ajuster en cours de route (NTP), d'où des valeurs
aberrantes isolées.

**Chronométrage interne, pas de processus** : dans les cinq langages, `t0`/`t1` sont lus **par le
script lui-même**, après que l'interpréteur (ou la JVM) a déjà démarré et — pour Ollin comme pour
Java — après que le code a déjà été compilé/chargé ; `bench_all.sh` ne chronomètre jamais le
processus de l'extérieur (`best_of` lit uniquement le `time: …s` que le script imprime). Démarrage,
chargement et fermeture sont donc HORS mesure pour tous, Java compris.

**Les benchmarks Java portent une boucle de PRÉCHAUFFE avant `t0`** (le corps mesuré, rejoué
quelques fois à effectif réduit, résultat jeté) : sans elle, une partie du temps mesuré refléterait
du bytecode interprété ou compilé C1, pas le code optimisé C2 auquel les quatre autres langages
n'ont pas cet équivalent à franchir. Mesuré sur `fib(35)` (30 M d'appels) : la préchauffe ne change
rien (le tir chronométré dépasse déjà le seuil de compilation à lui seul) — elle reste utile pour
les benchmarks plus courts (`calls`, `objects`), où ce n'est pas garanti. LuaJIT, un JIT à
**traces** (seuil de compilation à chaud très bas, de l'ordre de la cinquantaine de tours) et non un
compilateur par NIVEAUX comme la JVM, n'a reçu AUCUNE préchauffe : ses boucles, toutes à plusieurs
milliers de tours au moins, se réchauffent seules dans la fenêtre chronométrée.

⚠ **`objects`, `classes` (LuaJIT) et `closures` (Java) peuvent rendre des temps extrêmes —
vus, jusqu'à 0,0001s — et ce n'est pas une erreur de mesure.** Un JIT suffisamment fin (l'analyse
d'échappement de LuaJIT sur les tables, celle de HotSpot sur les fermetures) peut prouver qu'un
objet créé dans la boucle ne survit jamais à son itération et l'ÉLIMINER : la boucle se réduit
alors à de l'arithmétique de registres, sans jamais toucher le tas. C'est une capacité réelle de
ces moteurs sur ce code précis — les sommes de contrôle restent exactes — pas un artefact.
Côté Java l'effet est en plus **intermittent** plutôt que systématique : la compilation de fond
peut achever l'élimination avant ou après le tir chronométré, d'où un même binaire dont `closures`
saute entre 0,0003s et 0,057s d'un lancement à l'autre.

**Un correctif a été essayé puis RETIRÉ, mesure à l'appui : conserver chaque objet/fermeture dans
un tableau jusqu'à la fin de la boucle** (`keep[i] = obj`, relu une fois après coup) défait bien
l'élimination, mais au prix de changer le TRAVAIL du benchmark — un tableau d'un million d'éléments
à remplir, identique dans les cinq langages, qui ralentissait aussi Ollin/Lua/Python sans rapport
avec le sujet mesuré. Il rendait de plus le pool `ClosurePool`/`UpvaluePool` invisible à la
mesure : une fermeture conservée n'est jamais rendue au pool pendant la boucle, et son gain tombe
de −18,6 % à +1,7 % (bruit) dès que les fermetures survivent à leur itération. La priorité retenue
est la **stabilité des scripts** : `bench/bench_*.{ol,lua,py,java}` ne changent pas d'une session
à l'autre, pour que `icount-history.json` et toute comparaison dans le temps restent valides. Un
temps extrême pour LuaJIT/Java sur ces trois benchmarks est donc attendu et se documente ici,
plutôt que de se corriger dans le script.

| # | Benchmark | Script |
|---|-----------|--------|
| 1 | fib(35) récursif | `bench/bench_fib.*` |
| 2 | Boucle numérique 10M | `bench/bench_loop.*` |
| 3 | Création/accès map 100K | `bench/bench_objects.*` |
| 4 | Accès array 1M | `bench/bench_array.*` |
| 5 | Appels de fonctions 1M | `bench/bench_calls.*` |
| 6 | Fermetures : création (une upvalue capturée) + appel, 1M | `bench/bench_closures.*` |
| 7 | Chaînes : concaténation + interpolation 200K | `bench/bench_strings.*` |
| 8 | Classes : instanciation, méthode, héritage 200K | `bench/bench_classes.*` |
| 9 | Itération `for … in` tableau + map 2.4M | `bench/bench_iter.*` |
| 10 | Mandelbrot 200×200 (arithmétique flottante) | `bench/bench_float.*` |
| 11 | Entités : deux classes mises à jour par une méthode à chaque image, 1M | `bench/bench_entities.*` |

Chaque benchmark affiche une **somme de contrôle** identique dans les cinq langages (longueur totale, accumulateur, nombre d'itérations) : elle vérifie que toutes les versions font bien le même travail. Toute divergence signale une traduction fautive, pas un écart de performance.

**Aucun environnement n'est normatif — tous sont des cibles** (cf. « Stack ») :
- `bench_all.sh` localise seul les interpréteurs : Lua via `lua5.4`/`lua54`/`lua` dans le PATH (ou `C:\Tools\lua\lua55.exe` sous Windows), LuaJIT via `luajit`, Python via `python3`/`python`, Java via `java` (lancement de code source à fichier unique, `java bench_x.java`, sans `javac` séparé — disponible depuis le JDK 11). Une colonne affiche `N/A` si l'interpréteur manque.
  ⚠ `java -version` peut être précédé d'un avis « Picked up JAVA_TOOL_OPTIONS: … » (réglages de
  proxy de ce conteneur) sur la sortie que `bench_all.sh` lit pour composer l'en-tête : la version
  est cherchée par le motif `version "…"`, jamais par un `head -1` qui attraperait cet avis à la
  place.
- **Conteneur distant** : `lua5.4`, `luajit` et un JDK (`default-jdk-headless`) sont installés par `.claude/hooks/session-start.sh` (paquets apt), Python y est déjà. L'image ne fournit pas toujours ces interpréteurs et le conteneur est recréé à chaque reprise — si l'un manque malgré tout, `sudo apt-get install -y <paquet>` suffit ; **ne rien compiler depuis les sources** (perte de temps, et les sites amont — `lua.org` compris — sont bloqués par le proxy).
- **Ne jamais comparer des chiffres obtenus sur deux machines, ni sur deux sessions différentes** : ni les temps absolus ni les coefficients ne sont transposables (matériel, compilateur, version des interpréteurs). Un tableau de benchmarks ne vaut que pour la machine et le moment où il a été produit.
- Pour attribuer un écart à un changement de code, mesurer les binaires comparés sur la **même machine, dans la même série** (cf. tourniquet ci-dessous).

**Règles strictes pour les comparaisons :**
- Ne pas inventer de raison pour expliquer les écarts de performance — s'en tenir aux faits mesurés.
- **Sensibilité à la disposition du code (mesurée, ±7 % sur `fib`)** : tous les gestionnaires
  d'opcodes vivent dans une seule fonction (`run_goto`, computed-goto), donc modifier
  **n'importe quel** gestionnaire déplace l'adresse de tous les autres et change le
  comportement du cache d'instructions. Fait vérifié : ajouter 32 `nop` dans `op_TRY`, que
  `bench_fib.ol` n'exécute jamais, rend `fib` **7 % plus rapide**. Corollaire : un écart de
  quelques pour cent sur un benchmark dont le chemin d'exécution ne touche pas le code
  modifié n'est **pas** un coût réel — ne pas chercher à l'« optimiser », et surtout ne pas
  figer une disposition favorable (le prochain changement la défera). Pour attribuer un
  écart à un commit, mesurer en **tourniquet** (tous les binaires une fois par tour, puis
  minimum par binaire) : une mesure au meilleur de trois est trop bruitée.
- ⚠ **La disposition peut aussi déplacer le COMPTE d'instructions, pas seulement le temps.**
  Mesuré en ajoutant l'opcode `LEN` : le même gestionnaire, placé avant `op_HALT`, coûtait
  **+600 000 instructions (+1,9 %) au benchmark `loop`**, qui n'exécute jamais `LEN` ; placé au
  milieu des opérations binaires, le surcoût disparaît (−61). La cause n'est pas le travail mais
  l'allocation de registres de `run_goto`, partagée par tous les gestionnaires. Corollaire : une
  hausse constatée sur un chemin qui ne touche pas le code modifié se vérifie en DÉPLAÇANT le
  nouveau code avant d'être prise pour un coût réel.
- **« C'est la disposition du code » ne s'AFFIRME pas, ça se MESURE : `bash bench/icount.sh
  [<réf>] [<réf>]`.** Le script compte les instructions exécutées (callgrind), chiffre
  déterministe et indifférent à l'adresse du code comme au cache : il mesure le TRAVAIL.
  Instructions en hausse = coût réel à corriger ; instructions stables et temps qui bouge =
  placement, et il n'y a rien à optimiser. Sa sensibilité est vérifiée (+0,61 % pour quatre
  comparaisons ajoutées à `op_ADD`), donc un 0,00 % n'est pas un outil aveugle.
  Ne jamais invoquer la disposition sans avoir lancé ce script.
- **Le coût d'UNE opération se mesure par `bash bench/opcost.sh [<réf|binaire>] [<réf|binaire>]`** : une vingtaine
  d'instructions du langage (lecture de champ, appel de méthode, création d'instance…), chacune exécutée N fois et
  ramenée à des instructions par opération, à côté de Lua 5.4 ou entre deux moteurs. C'est l'outil pour juger un
  changement de la VM opération par opération ; `icount.sh` reste celui des repères historiques (`fib`, `loop`,
  `map`, `entities`).
- **Une série nouvelle d'`icount-history.json` se REMPLIT sur le passé**, en reconstruisant chaque jalon et en y
  comptant le script : la vue exige que chaque jalon porte toutes les séries. Le script doit donc tourner sur le
  plus ancien moteur de la série (20/06) — c'est pourquoi `bench_entities.ol` remplit son tableau par indice et non
  par `push`, qui n'existait pas encore, et pourquoi `entities_script` (`bench/lib.sh`) retire l'horloge.
- **Une mesure de dérive ne vaut que sur les commits qui touchent le MOTEUR** (`vm.cpp`,
  `value.h`, `compiler.cpp`, `opcode.h`, `vm.h`, `collections/`). Les jalonner par « les N
  derniers commits » ne prouve rien : la plupart portent sur les tests, la web app ou les
  exemples, et un compte d'instructions y est stable par construction. `git log -- src/vm.cpp
  src/value.h src/compiler.cpp src/opcode.h src/vm.h src/collections/` donne les bons jalons.
  ⚠ Le conteneur distant part d'un **clone superficiel** (`.git/shallow`, ~60 commits) :
  `git fetch --unshallow origin` est nécessaire avant toute mesure d'histoire, sinon
  l'historique du moteur paraît ne compter que trois ou quatre commits.
- **Ce que la dérive vaut réellement — mesuré sur les 34 journées de commits moteur du
  20/06 au 18/08** (une journée sur deux mois entiers, `bench/icount.sh`) :

  | | 20/06 | 18/08 | bilan |
  |---|---|---|---|
  | `fib` | 121 470 752 | 97 753 231 | **−19,5 %** |
  | boucle | 112 555 011 | 32 603 058 | **−71,0 %** (÷3,4) |
  | map | 101 653 234 | 52 997 247 | **−47,9 %** (÷1,9) |

  Le travail bouge dans les DEUX sens, et fortement : il faut le mesurer, jamais le
  supposer. Hausses réelles constatées — +9,4 % (`switch`), +7,7 % (suppression de
  `T_MODULE`), +4,6 % (globales `W`/`H`), +1,8 % (expansion de `...`, `CX`/`CY`), +1,2 %
  (les varargs de l'appelant relevés au-dessus de la fenêtre de l'appelé — un garde par appel,
  contre une corruption silencieuse : cf. `push_frame`), +0,6 %
  (inline cache, variable par itération). Gains — **−67 % sur la boucle** (chemin rapide
  `FOR_PREP`/`FOR_LOOP` + compteur de tours), −35 % sur la map (`StringTable` robin_hood),
  −8 % sur `fib` (clés calculées), −5,5 % (clé `len` par pointeur). Il n'y a donc aucune
  dette qui s'accumule, et surtout pas parce que « rien ne bouge » : les gains ont
  largement dépassé les coûts.
- **Limite de méthode à énoncer avec tout tableau d'histoire** : un jalon par JOURNÉE
  mesure l'état en fin de journée, donc l'écart cumule TOUS les commits du jour et le sujet
  affiché (le dernier) n'en porte ni le mérite ni le blâme. Exemple vérifié : le −67 % de la
  boucle apparaît sous « renuméroter les tags », un commit de 34 lignes dans `value.h` qui
  annonçait « loop neutre » — l'intervalle contenait quatorze commits, dont le chemin rapide
  du `for` numérique. Attribuer un écart à un commit précis demande de mesurer CE commit.
- **Jusqu'où on peut remonter (sondé)** : le dépôt part du 12/06/2026, mais la borne n'est
  pas git — c'est le LANGAGE. Au 12/06 la cible s'appelle `tau` (renommage ultérieur) et
  refuse `<=`, `for i = 1, n` et les maps ; du 13 au 18/06 seul `fib` s'exécute ; **à partir
  du 20/06 les trois scripts passent**. Le 19/06 part en *segmentation fault* sur `fib`, et
  le 25/06 ne compile pas : deux trous inévitables dans une série qui traverse ces dates.

## Tests graphiques — DEUX chaînes qui MARCHENT (ne pas conclure « cassé »)

**Mémo** : ces deux moyens de test fonctionnent dans l'environnement (Xvfb, chromium,
GL logiciel et `build-gfx/` sont présents). Si un échec survient, c'est un détail
(chemin, serveur, sandbox), PAS une impossibilité — corriger le détail, ne pas
abandonner ni redemander.

### A. Desktop raylib sous Xvfb (le plus simple, PRIVILÉGIER)
Le build natif par défaut utilise le **stub graphique** (`gfx` = nil → un script
graphique NE tourne PAS avec `./build/ollin`). Pour le rendu réel sans navigateur :
- `build-gfx/ollin` est **construit automatiquement en tâche de fond au démarrage de
  session** (hook `session-start.sh`), gitignoré donc reconstruit à chaque reprise.
  **Avant un test xvfb**, vérifier qu'il est prêt : présence de `build-gfx/.ready`
  (ou de `build-gfx/ollin`). Si absent (build de fond pas fini ou échoué), le
  construire soi-même : `bash tools/native-gfx.sh` (rapide, source raylib en cache).
- `bash tools/native-gfx.sh` → `build-gfx/ollin` (raylib desktop, `-DOLLIN_NATIVE_RAYLIB=ON`).
  Réutilise la source raylib du build WASM (`build*/_deps/raylib-src`, github bloqué par
  le proxy → ni clone ni FetchContent ; pas de vendoring). Compile aussi = valide le C++
  raylib desktop.
- `bash tools/run-headless.sh <script.ol>` → exécute sous `xvfb-run` (GL llvmpipe).
- **Lire des pixels exige de vider le batch rlgl d'abord** (`rlDrawRenderBatchActive()`) :
  la composition de la render texture n'est qu'un quad EN ATTENTE, et lire l'écran avant son
  exécution rend une image entièrement **noire** (constaté au navigateur sur la capture du
  mode plein écran). `flush_pending_screenshot` vide donc le batch une fois, pour le fichier
  comme pour la capture mémoire.
- Capture : `gfx.screenshot("f.png")` — **chemin RELATIF** au répertoire courant
  du processus (`run-headless.sh` se place à la racine du dépôt). La capture est **différée en fin de frame** → elle contient
  l'écran composé (pas la RenderTexture). Le script doit **terminer** (`gfx.quit()`
  après la capture) sinon la boucle tourne à l'infini sous Xvfb.
- Inspecter les pixels (pas de PIL/imagemagick) : via chromium (voir B) sur `file://…png`
  → `drawImage` + `getImageData` (centroïde, bbox, couleur d'un pixel).

### A bis. SDL + OpenGL ES 3 (le chemin des consoles portables Linux)
`GLES=1 bash tools/native-gfx.sh` → `build-gles/ollin` (raylib sur SDL2, contexte GLES 3 ; `libsdl2-dev` requis, `-DOLLIN_GLES=ON`). C'est
le chemin graphique que prendrait un Anbernic sous ROCKNIX (Mesa/Panfrost), essayé ici sur le GLES 3.2 de Mesa : `OLLIN_GFX=build-gles/ollin
bash tests/run_gfx.sh` passe en entier. `OLLIN_GLES` ne change que l'en-tête des shaders (`#version 300 es`, comme le WASM) et les
bibliothèques liées (`GLESv2`, `EGL`, que la plateforme SDL de raylib ne lie pas). ⚠ **Sur un contexte GLES, `LoadImageFromTexture` passe par un
framebuffer temporaire et laisse celui par défaut lié** : une lecture de pixels faite dans `draw()` (`image.getPixel` sur une image chargée ou
un rendu) envoyait tout le dessin suivant dans le vide, sans erreur — c'est ce que le commentaire de `new_render_handle` disait déjà pour le
WASM. `read_texture_pixels` (image_module.cpp) rend le framebuffer de l'image courante ; le piège est figé dans `tests/gfx_image_frame_test.ol`
(mutation vérifiée : il échoue sur `build-gles` sans la correction, et passe sur le GL de bureau dans les deux cas). Non mesuré : la vitesse
sur un vrai appareil, ni Panfrost lui-même.

**Cible réelle, lue dans l'image ROCKNIX RK3566 du 29/05/2024** (téléchargée depuis archive.org, `SYSTEM` dépaqueté dans un dossier à part) :
glibc 2.38, libstdc++ jusqu'à `GLIBCXX_3.4.30`, SDL 2.30.3 (pilotes Wayland et offscreen), OpenGL ES 3.2. ⚠ **Cette image livre le pilote
Mali PROPRIÉTAIRE** (`libmali`, Bifrost G52 g13p0, `libEGL`/`libGLESv2` de `usr/lib/mali`) **à côté de Mesa/Panfrost** (`panfrost_dri.so`) :
le GLES que verra le moteur n'est donc pas forcément celui de Mesa. ⚠ **Un binaire aarch64 construit par le GCC 13.3 d'Ubuntu exige
`GLIBCXX_3.4.32` (`ios_base_library_init`) et ne démarre pas sur cette libstdc++** : le lier avec `-static-libstdc++ -static-libgcc` (la glibc
demandée, 2.38 au plus, est celle du système). Vérifié sous `qemu-aarch64` avec la racine de l'image comme sysroot : `tests/syntax.ol` passe,
`gfx` est un vrai module ; l'ouverture d'une fenêtre échoue faute de GPU (`Failed to initialize graphics device`), donc le rendu sur la
puce n'est toujours pas vu. Une racine de sysroot doit relier `lib` à `usr/lib` par un lien RELATIF, sinon qemu cherche `/lib/ld-linux-aarch64.so.1`
sur l'hôte.

### B. Web / WASM via Playwright (chromium)
- `playwright` est installé par le hook de session, **en GLOBAL** (`npm install -g`), et
  chromium est dans `/opt/pw-browsers/`. Il n'y a PAS de `node_modules` à la racine du dépôt :
  node ne résout pas les modules globaux depuis un dossier quelconque, donc
  `require('playwright')` échoue avec « Cannot find module ». **Lancer avec
  `NODE_PATH=$(npm root -g) node script.js`** — et ne jamais conclure que playwright est
  absent sur ce seul message (vérifier `npm ls -g --depth=0`).
- Le message « Failed to install browsers » du démarrage de session vient du
  `playwright install --with-deps` (apt bloqué par le proxy sur les PPA) : le paquet npm et le
  navigateur, eux, sont bien là.
- `chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--no-sandbox'] })`
  suffit (pas de GPU dans le conteneur, WebGL2 en logiciel).
- Charger une page/capture : `file://` marche direct (aucun réseau). Pour le playground,
  servir `docs/` en local puis charger `http://127.0.0.1:PORT/index.html#/playground`,
  injecter du code via `window.__ollinView.dispatch(...)`, cliquer `#run-btn`, puis lire
  `#canvas` (drawImage→getImageData) = **vrai composite affiché**.
- ⚠️ Piège : lancer le serveur HTTP en arrière-plan (`python3 -m http.server &`) dans la
  MÊME commande shell peut faire échouer la commande (exit 144, bind réseau/sandbox).
  Contournements : `dangerouslyDisableSandbox`, `--bind 127.0.0.1`, ou **préférer la
  chaîne A (xvfb)** qui n'a pas besoin de serveur. Le `file://` d'un PNG, lui, marche.
  **Le plus fiable pour tester le playground** : un **serveur HTTP node in-process**
  dans le MÊME script que Playwright (`http.createServer` servant `docs/` avec les
  bons MIME .js/.wasm/.json, puis `chromium.launch`) — évite le process python en
  arrière-plan (exit 144). Charger `http://127.0.0.1:PORT/index.html#/…`, injecter du
  code via `window.__ollinView.dispatch(...)`, cliquer `#run-btn`, lire `#canvas`.

Le WASM reste la cible de déploiement (playground). Ne rien committer de `build-gfx/`
(ignoré par `build*/`).

## Style C++ (formatage)

Les règles mécaniques sont dans `.clang-format` (référence autoritaire). Ce qui suit complète ce que clang-format ne couvre pas.

| Règle | Valeur |
|-------|--------|
| Indentation | 4 espaces, pas de tabs |
| Colonne max | 120 |
| Accolades | K&R : ouvrante sur la même ligne |
| Alignement colonne | Non : un seul espace entre type et nom |
| One-liners | Interdits : corps de fonction toujours sur une nouvelle ligne indentée |
| Une instruction par ligne | Strict : jamais deux `;` sur la même ligne — boucles, `if`, `return` toujours sur des lignes séparées |
| Pointeurs/références | Collés au type : `int*`, `const Foo&` |
| Espace avant `(` | Uniquement pour les mots-clés (`if`, `while`, `for`) — jamais pour les appels |
| Includes | Header propre en premier (`"foo.h"`), puis STL (`<vector>`) |

**Visitor/StmtQuery** : chaque `visit()` override sur sa propre ligne avec corps indenté, même si court :
```cpp
void visit(const WhileStmt& s) override {
    run(s.body);
}
```

## Conventions de nommage

| Surface | Convention | Exemples |
|---|---|---|
| **API Ollin** (fonctions/méthodes de modules exposées aux scripts) | **camelCase** | `beginDraw`, `strokeSize`, `setPos`, `noiseSeed`, `getPixel` |
| **API Ollin** (constructeurs / classes) | **PascalCase** | `Color`, `Quat`, `Camera`, `Light` |
| **Interne C++** (fonctions, méthodes, helpers, statiques, variables) | **snake_case**, préfixe module quand pertinent | `gfx_begin3d`, `cam_set_pos`, `math_rand`, `make_builtin`, `map_set`, `alloc_reg` |
| **Interne C++** (statiques de fichier) | préfixe `s_` + snake | `s_target`, `s_run_active` |
| **Interne C++** (types / classes) | **PascalCase** | `Value`, `Chunk`, `Frame` |

- **Règle stricte, côté API Ollin : jamais de `snake_case`.** Le nom exposé (1ᵉʳ argument de `map_set(..., make_builtin(...))`) peut différer du nom C++ interne (ex. exposé `setPos` ↔ interne `cam_set_pos`). Les méta-méthodes (`__str`, `__add`, `init`) sont exemptées.
- **Règle stricte, côté C++ interne : `snake_case` partout.** Une seule convention pour tout le code du moteur (choix de cohérence interne, indépendant de l'API langage). Le C++ « parle la même langue » que la STL qu'il appelle. **Exceptions** (axes orthogonaux, pas des choix de casse) : types/classes en `PascalCase`, statiques préfixés `s_`, méta-noms `__…` du langage, et **identifiants externes conservés tels quels** — API raylib/rlgl (`rl*`/`gl*`), méthodes `emscripten::val` (`isNumber`, `isNull`…), champs de structs raylib (`vaoId`, `texId`, `meshMaterial`…). Les noms d'API exposés et les identifiants GLSL des shaders vivent dans des **littéraux de chaîne** → hors casse C++. **Les blocs `EM_ASM({…})` sont du JavaScript stringifié par la macro (PAS un littéral de chaîne)** : leurs identifiants JS (`getElementById`, `srcObject`, `createElement`…) restent en camelCase et sont neutralisés par span équilibré (comme dans `check_naming.sh`) — un renommage naïf par mot les casserait.
- **Garde-fou** : `tests/check_naming.sh` (inclus dans `tests/run.sh`) vérifie les **deux sens** — (1) aucun builtin exposé ne contient de `_` ; (2) aucun identifiant camelCase dans le **code** C++ (chaînes/commentaires ignorés), hors liste blanche externe (`rl*`/`gl*`, méthodes `emscripten::val`, champs raylib). Un nouvel identifiant camelCase interne fait échouer le test.
- **Le module graphique s'appelle `gfx`, SANS alias `graphics`** (décision de l'utilisateur : un nom court pour la lecture et la taille du code ; `gfx` est aussi le préfixe C++ interne `gfx_`). Les fichiers C++ gardent leur nom (`graphics_module.cpp`, `graphics3d.cpp`…). Un programme qui écrit encore `graphics.` échoue à la compilation (`undeclared variable 'graphics'`) : le moteur ne migre aucun script. **AUCUNE migration automatique des projets** (décision de l'utilisateur, seul utilisateur de l'application : la table `OLD_NAMES` et la réécriture à l'ouverture d'un projet ont existé, puis ont été retirées une fois ses projets migrés). Un renommage sans alias oblige donc à corriger À LA MAIN les projets de `ludowik/ollin-projects`, le dépôt où le playground synchronise ses projets (rattaché à la session par `add_repo`, accès en écriture, cloné dans `/home/user/ollin-projects`) : chercher l'ancien nom DANS CE DÉPÔT, puis **lancer chaque projet** (`xvfb-run -a ./build-gfx/ollin <projet>/main.ol`, `timeout 5`, code 124 = tourne encore, donc sans erreur) — une recherche par mots ne suffit pas, elle avait raté `array.add` et `insert(v)` à un seul argument. Les copies locales du navigateur (IndexedDB) font foi lors d'un envoi : après une correction du dépôt, l'utilisateur doit les rafraîchir (rouvrir le projet depuis GitHub), sans quoi un envoi remet les anciens noms. ⚠ Un rappel renommé ne plante pas : le moteur ne l'appelle simplement plus. Les exemples du dépôt `ollin` sont corrigés avec le renommage, par le même commit.
- **Code utilisateur** (`.ol`) : aucune contrainte imposée par le langage (le nommage des variables/fonctions de l'utilisateur est libre).

## Commentaires (règle générale — moteur C++ ET code Ollin)

**Minimiser les commentaires : le code doit s'auto-documenter** (noms explicites, petites
fonctions, découpage clair) plutôt que d'être paraphrasé.

- **Garder** uniquement les commentaires à valeur ajoutée : le **pourquoi** — intention,
  invariant, piège non évident, décision/contrainte, ordre requis, référence.
- **Supprimer le bruit** : commentaire qui répète ce que le code dit déjà (le *quoi*),
  redite du nom d'une fonction/variable, évidence, commentaire périmé, séparateurs décoratifs.
- S'applique à **tout code écrit ou édité** (C++ du moteur comme `.ol`). Ne pas ré-ajouter de
  bruit lors d'une modification. Cette règle prime sur le style verbeux hérité.

**Où va la documentation d'un exemple (décision de l'utilisateur)** : l'en-tête d'un `.ol` tient en une
phrase (ce que c'est) et le paragraphe de l'idée qui le distingue. Ce qui se joue (`description`,
`controls`) est dans `docs/samples/index.json` ; le pourquoi d'une règle, en commentaire devant la
fonction qui l'applique ; les longs récits (protocole de `stage.ol`, vérification d'un traceur) dans un
`README.md` du dossier. Jamais dans un en-tête : le plan des fichiers (les `import` le disent),
l'historique (git le garde), les contrôles.

## Maintenance de CLAUDE.md

**Le critère d'entrée (règle permanente)** : une ligne mérite ce fichier seulement si, SANS elle,
une session future prendrait une mauvaise décision. Pas « est-ce intéressant » — « est-ce que son
absence coûte ». Trois familles passent ce test :

1. **Les pièges invisibles dans le code** — un deque plutôt qu'un vecteur, le sens d'un filtre,
   une comparaison de builds qui n'a de sens qu'à `CMAKE_BUILD_TYPE` égal. Ils se paient en
   heures perdues et rien dans le source ne les dit.
2. **Les résultats négatifs mesurés** — une idée essayée, chiffrée, retirée. Leur valeur entière
   est d'empêcher de la refaire.
3. **Les décisions de l'utilisateur** — le dépôt en anglais, pas de mention de Claude dans
   l'historique, `todo.md` hors de portée. Aucun code ne les exprime.

**Jamais d'information propre à un EXEMPLE** (`docs/samples/`) — son fonctionnement, ses réglages, ses
mesures, ses choix de conception : règle de l'utilisateur. Cela vit dans les commentaires de l'exemple
lui-même. CLAUDE.md ne décrit que le moteur, l'outillage et les décisions ; une fonction du moteur
n'y cite un exemple que si l'absence de cette mention ferait prendre une mauvaise décision.

**Ce qui n'y a PAS sa place** : le chiffre d'un remaniement neutre (c'est un journal de séance) ;
la description d'un mécanisme que le code dit déjà, et qu'un commentaire à côté du code tiendra à
jour parce qu'on l'édite en même temps que lui. Quand une explication vaut d'être écrite mais
appartient à un fichier, **elle va dans ce fichier** et CLAUDE.md y renvoie : deux textes qui
disent la même chose finissent toujours par diverger, et c'est celui du dépôt qu'on lit en
travaillant.

Mettre à jour ce fichier dès qu'un point remplit ce critère : architecture, conventions,
décisions, règles d'outillage. Ne pas documenter ce qui n'est pas encore implémenté.

## Format d'instruction (64-bit)

Trois formats fixes, tous sur 64 bits (Instr = uint64_t), 16 bits par champ :

| Format | Bits [63:48] | Bits [47:32] | Bits [31:16] | Bits [15:0] | Usage |
|--------|-------------|-------------|------------|-----------|-------|
| ABC    | OP          | A           | B          | C         | ops 3-adresses |
| ABx    | OP          | A           | Bx (32 bits)          || reg + index/adresse |
| Bx     | OP          | 0           | Bx (32 bits)          || saut inconditionnel |

**Les plafonds qui en découlent** : 65 535 registres par cadre, 65 535 upvalues par fonction,
**65 535 fonctions** par programme (le champ de `CALL_FUNC`), et 4 294 967 295 constantes,
identifiants ou instructions. Le seul qu'un programme réel peut encore rencontrer est celui des
fonctions, et `tests/check_func_limit.sh` le garde.

**Les largeurs vivent dans `src/opcode.h`, et NULLE PART ailleurs.** Le rangement, les
accesseurs, les cinq plafonds du moteur et leurs messages d'erreur en sont dérivés, un
`static_assert` refusant un jeu de largeurs qui ne remplit pas le mot. Un opérande est déclaré
par son RÔLE (`RegIdx`, `FuncIdx`, `PoolIdx`, `CodeAddr`) et non par sa largeur du jour, et les
constructeurs d'instruction prennent des VALEURS : le transtypage à chaque site d'émission —
il y en avait près de 400 — est ce qui tronquait un indice en silence, et c'est exactement la
faute que les élargissements de `CALL_FUNC` ont produite deux fois. Le contrôle résiduel est un
`assert`, donc gratuit en `Release` ; les vraies gardes restent là où l'indice est délivré.

**Le passage de 32 à 64 bits a été un changement de SIX lignes**, ce qui est tout l'intérêt de
la centralisation des largeurs : `k_op_bits` et `k_field_bits` à 16, `Instr` en `uint64_t`,
`OpByte` et `Field` en `uint16_t`, `Wide` en `uint32_t` — rien d'autre. Vérifié au-delà de la suite : un appel à
300 arguments, refusé par l'ancien format sur la limite des 255 registres, passe ; un programme de
70 000 fonctions est refusé en nommant 65 535 ; les trois exemples les plus lourds (modèles 3D,
`invaders`, monde voxel) tournent sous Xvfb sans une erreur ; et le playground WASM exécute au
navigateur un programme mêlant récursion, map, chaînes et classes avec les bonnes valeurs.

⚠ **Le +1,50 % / +1,93 % relevé avant de livrer était une TRONCATURE, pas la taille du flux**,
et l'erreur de raisonnement vaut d'être gardée : `icount` compte les instructions EXÉCUTÉES, donc
un bytecode deux fois plus gros ne s'y voit pas — l'expliquer par là était faux. La cause réelle
est que `i_op` rendait un `uint8_t` écrit en dur alors que le champ passait à 16 bits, ce qui
ajoutait une troncature à **chaque** dispatch. Vérifié dans les deux sens : l'ancien chiffre se
reproduit à l'identique sur son commit (+1,50 % / +1,93 % / +0,32 %), et il revient sur l'arbre
actuel dès qu'on remet `OpByte` en `uint8_t` (+1,51 % / +1,93 % / +0,36 %). C'est donc le constat
de revue « `i_op` renvoie une largeur écrite en dur » qui portait tout le coût.

**CE QUE LE FORMAT COÛTE, mesuré — ce n'est pas un gain de performances, c'est un ÉCHANGE.** Le
plafond de fonctions et celui des registres passent de 255 à 65 535 ; le prix est de l'ordre d'un
pour cent de travail. Relevé en reconstruisant un binaire 32 bits depuis l'état courant du dépôt
(seules les six lignes de largeurs remises à l'ancien jeu, même `Release`, même compilateur), les
deux comparés dans la même série, sur les benchmarks COMPLETS : boucle **+1,05 %**, tableau
**+0,80 %**, `fib` **+0,42 %** d'instructions pour le format 64 bits. ⚠ Les `−0,00 %` relevés le
jour de la livraison venaient des scripts RÉDUITS d'`icount.sh` ; « neutre » était donc trop fort,
et c'est le choix des scripts qui faisait la différence, pas le binaire.

**Le TEMPS est mesuré, et il ne justifie PAS de revenir à 32 bits** (tourniquet, sept tours,
minimum par binaire) : `fib` −1,97 %, boucle +6,26 %, tableau +10,31 %, map +1,40 %, classes
+1,23 %. L'écart change de signe selon le repère et reste dans l'ampleur des effets de disposition
(±7 % constatés sur `fib`), donc il ne s'attribue pas proprement au format ; et revenir remettrait
le plafond de 255 fonctions, qui était le motif du changement.

⚠ **Le cache d'instructions est ÉCARTÉ par la mesure, pas par le raisonnement** : c'était
l'explication attendue d'un flux deux fois plus gros, et elle est fausse. Simulation des caches sur
la boucle — 5 106 défauts I1 et 4 293 défauts LLi en 32 bits, contre 5 108 et 4 296 en 64 bits.
Identiques. Ne pas la ressortir.

⚠ **Le rendu est inchangé, et c'est un DIFFÉRENTIEL, pas une lecture de couleur** : la même scène
capturée sous Xvfb donne un PNG identique à l'octet avec les deux formats. La capture sort blanche
dans cette sonde (la lecture par `image.getPixel`, ou le moment de la capture sous Xvfb, reste à
éclaircir) — donc elle ne prouve pas ce qui est dessiné, seulement que les deux formats dessinent
la même chose. ⚠ Et une première version de cette comparaison ne valait RIEN : la chaîne de
commandes s'était interrompue avant de remettre l'ancien en-tête, si bien que le binaire était
comparé à lui-même. Vérifier le `using Instr` du fichier avant de conclure à une égalité.

## Opcodes VM

**La liste des opcodes est UNE seule, `OLLIN_OPCODES` dans `src/opcode.h`** : l'enum `Op`, la table d'aiguillage de
`run_goto` et les noms du désassembleur en sont engendrés, et le second argument (la FORME : `ABX_K`, `ABC_FUNC`…) dit
seulement au désassembleur ce qu'un opérande désigne. Ajouter un opcode, c'est une ligne de la liste et une étiquette
`op_<NOM>` dans `run_goto` ; `tests/check_dump.sh` exige ensuite qu'un script de test le fasse émettre.
**Lire le bytecode d'un script : `./build/ollin --dump <script>`**, avant de raisonner sur ce que le compilateur produit.
⚠ **Les noms et les fins de corps des fonctions du dump vivent dans le `Compiler` (`func_debug()`), PAS dans le `Chunk`** : un champ de plus
dans `Chunk` a coûté +0,26 % d'instructions sur le script `map` d'`icount.sh`, en changeant une décision de mise en
ligne dans `run_goto` (un destructeur de chaîne appelé hors ligne), alors que la VM ne lit jamais un nom. Toute
donnée réservée à l'outillage reste hors des structures que la VM manipule.

| Opcode        | Format | Opérandes                  | Description                                      |
|---------------|--------|----------------------------|--------------------------------------------------|
| LOAD_K        | ABx    | A=dest, Bx=const_idx       | R[A] = constants[Bx]                             |
| LOAD_NIL      | A      | A=dest                     | R[A] = nil                                       |
| MOVE          | AB     | A=dest, B=src              | R[A] = R[B]                                      |
| LOAD_GLOBAL   | ABx    | A=dest, Bx=ident_idx       | R[A] = globals[Bx]                               |
| STORE_GLOBAL  | ABx    | A=src, Bx=ident_idx        | globals[Bx] = R[A]                               |
| ADD/SUB/MUL/DIV/MOD | ABC | A=dst, B=lhs, C=rhs   | R[A] = R[B] op R[C]                              |
| IDIV          | ABC    | A=dst, B=lhs, C=rhs        | R[A] = floor(R[B] / R[C])  (INT//INT → INT)      |
| POW           | ABC    | A=dst, B=base, C=exp       | R[A] = R[B] ^ R[C]  (INT^INT(≥0) → INT ; sinon FLOAT ; '^' = puissance, modèle Lua) |
| NEGATE / NOT  | AB     | A=dst, B=src               | R[A] = -R[B] / !R[B]                            |
| AND           | ABC    | A=dst, B=lhs, C=rhs        | R[A] = vrai si les deux sont vrais — **réservé aux comparaisons chaînées** ; les opérateurs `and`/`or` du langage compilent en court-circuit (JUMP_IF_FALSE + MOVE, sémantique valeur Lua). Il n'y a pas d'opcode `OR` : aucun émetteur, retiré |
| EQ/NEQ/GT/LT/GE/LE | ABC | A=dst, B=lhs, C=rhs  | R[A] = 1.0 si vrai sinon 0.0 ; GT/LT/GE/LE : nombres OU deux strings (ordre lexicographique) |
| JUMP          | Bx     | Bx=addr                    | ip = Bx                                          |
| JUMP_IF_FALSE | ABx    | A=cond_reg, Bx=addr        | si falsy(R[A]) → ip = Bx (aussi : appel optionnel f?()) |
| COND_JUMP     | ABx    | A=cond_reg, Bx=addr        | même saut, émis par `compile_condition` juste après la comparaison d'un `if`/`elseif`/`while`/`case` qui écrit R[A] : le chemin rapide de la comparaison prend le saut lui-même et n'écrit pas le booléen (cf. « Comparaison fusionnée avec son saut ») |
| CALL_FUNC     | ABC    | A=call_base, B=func_idx, C=argc | appel fonction utilisateur — `B` borne le nombre de fonctions d'un programme (cf. `k_max_func`) |
| RETURN        | AB     | A=first_reg, B=count       | copie R[A..A+B-1]→R[0..B-1], pop frame          |
| RETURN_V      | ABC    | A=first_reg, B=n_explicit, C=1 sans varargs | retourne n explicites + varargs (C=0), ou les n seuls (C=1 : tout retour d'une fonction variadique, cf. « varargs SOUS le cadre »), pop frame |
| LOAD_VARARGS  | AB     | A=dest, B=count (0=all)    | R[A..] = varargs du frame courant               |
| TRY           | ABx    | A=catch_reg, Bx=catch_addr | empile handler{catch_addr, catch_reg}            |
| POP_TRY       | —      |                            | dépile le handler (try body ok)                  |
| THROW         | A      | A=value_reg                | lance R[A] → restaure frame → jump handler      |
| NEW_MAP       | A      | A=dest                     | R[A] = nouvelle map vide                         |
| GET_INDEX     | ABC    | A=dst, B=obj, C=key        | R[A] = R[B][R[C]]  (map: Value key, array: int 1-based) |
| SET_INDEX     | ABC    | A=obj, B=key, C=val        | R[A][R[B]] = R[C]  (map: Value key, array: int 1-based) |
| MAKE_ITER     | AB     | A=dest, B=src              | R[A] = iterator(R[B])  (Map ou Array)            |
| BAND          | ABC    | A=dst, B=lhs, C=rhs        | R[A] = R[B] & R[C]  (entiers)                   |
| BOR           | ABC    | A=dst, B=lhs, C=rhs        | R[A] = R[B] \| R[C]  (entiers)                  |
| BXOR          | ABC    | A=dst, B=lhs, C=rhs        | R[A] = R[B] ~ R[C]  (entiers ; '~' binaire = XOR, modèle Lua) |
| BNOT          | AB     | A=dst, B=src               | R[A] = ~R[B]  (entier)                          |
| BLSHIFT       | ABC    | A=dst, B=lhs, C=rhs        | R[A] = R[B] << (R[C] & 63)  (entiers)           |
| BRSHIFT       | ABC    | A=dst, B=lhs, C=rhs        | R[A] = R[B] >> (R[C] & 63)  (entiers)           |
| NEW_ARRAY     | A      | A=dest                     | R[A] = []  (array vide)                          |
| ARRAY_PUSH    | AB     | A=arr, B=val               | R[A].push(R[B])                                  |
| FOR_ITER_NEXT | ABx    | A=block_base, Bx=end_addr  | R[A]=iter; next→R[A+1]=key,R[A+2]=val; épuisé→Bx |
| FOR_PREP      | ABx    | A=ctl, Bx=exit_addr        | for numérique : R[A..A+2]=i,limite,pas ; valide, fige int/float ; vide → ip=Bx ; sinon (int) R[A+1] ← compteur de tours restants, tombe dans le corps |
| FOR_LOOP      | ABx    | A=ctl, Bx=body_addr        | int : si compteur R[A+1]≠0 → décrémente, i+=pas, ip=Bx (corps) ; sinon sortie. float : i+=pas + comparaison de limite |
| LOAD_FUNC     | ABx    | A=dest, Bx=func_idx        | R[A] = T_FUNCTION (référence à funcs[Bx])        |
| CALL_DYN      | ABC    | A=arg_base, B=func_reg, C=argc | appel via T_FUNCTION ou T_CLOSURE dans R[B]  |
| MAKE_CLOSURE  | ABx    | A=dest, Bx=func_idx        | R[A] = Closure{func_idx, capture upvals depuis frame courant} |
| GET_UPVAL     | AB     | A=dest, B=upval_idx        | R[A] = upval[B]  (ouverte: regs[base+idx], fermée: uv.val) |
| SET_UPVAL     | AB     | A=src, B=upval_idx         | upval[B] = R[A]                                  |
| NEW_CLASS     | ABx    | A=dest, Bx=(constante du nom << 1) \| parent | R[A] = nouvelle classe vide (T_CLASS) ; si le bit de poids faible est posé, la classe parente est dans R[A] |
| CALL_METHOD   | ABC    | A=base, B=mode, C=argc | R[A]=fn, R[A+1]=receiver puis RÉSULTAT, R[A+2..]=args ; self auto si instance — le cadre part alors de A+1 et AUCUN argument ne bouge (sans self, ils glissent d'un cran sur le receveur). La fonction est lue en place dans R[A]. ⚠ Copie, déplacement et référence ont chacun coûté, à un moment, une instruction de plus à l'addition de `loop`, qui n'appelle aucune méthode (allocation de registres de `run_goto`) : la forme se choisit en mesurant `loop`. **B est le MODE de la queue** : 0 aucune, 1 `...` (varargs du cadre), 2 un appel (`last_results_`) — C étant alors le nombre d'arguments FIXES |
| SPREAD_RESULTS| AB     | A=base, B=n                | destructuration multi-retour : met R[A+last_results..A+n-1] à nil (émis après l'appel ; last_results = nb réel de valeurs renvoyées) |

**Destructuration multi-retour : UN seul chemin, deux appelants.** `var a, b = f()` (`visit(VarDeclStmt)`) et `a, b = f()` (`visit(MultiAssignStmt)`) émettent la même séquence — appel compilé à une base connue, `MOVE_RESULTS` si l'appel a produit ses valeurs ailleurs, puis `SPREAD_RESULTS`. La réaffectation ne l'avait pas : elle ne comptait qu'une valeur et les cibles suivantes lisaient les temporaires voisins, donc des valeurs décalées (`a, b, c = f()` donnait `1, 1, 2` pour un retour `1, 2, 3`). Toute nouvelle forme de cible doit passer par ce chemin, pas le réinventer.
| LEN           | AB     | A=dst, B=src               | `R[A] = longueur de R[B]` — l'opérateur `#`, un opcode et non un appel à `len` par nom (un `var len` du script l'interceptait) |
| SWITCH        | ABx    | A=sujet, Bx=table          | saut indexé par l'entier de `R[A]` dans `chunk.switch_tables[Bx]` (cf. « Table de sauts du `switch` ») |
| SEAL_ENUM     | A      | A=map                      | `R[A].kind = ENUM` — la map devient constante (cf. « Type enum ») |
| CLOSE_UPVALS  | A      | A=premier registre          | ferme les upvalues ouvertes dont `reg_idx >= A` (fin d'itération de boucle) |
| CLEAR_REGS    | AB     | A=premier registre, B=nombre | `R[A..A+B-1] = nil` : les temporaires d'une instruction terminée (cf. « Un temporaire mort ne retient rien ») |
| ADDK/SUBK/MULK/MODK/EQK/NEQK/GTK/LTK/GEK/LEK | ABC | A=dst, B=lhs, C=index de constante | comme `ADD`… mais l'opérande DROIT est `constants[C]` : un littéral n'a plus de `LOAD_K` (cf. « Opérande constant à droite ») |
| GET_INDEXK / SET_INDEXK | ABC | `R[A] = R[B][constants[C]]` / `R[A][constants[B]] = R[C]` | la CLÉ est une constante du pool (nom de champ, indice littéral) : plus de `LOAD_K` avant l'accès ; repli sur `LOAD_K` + `GET_INDEX`/`SET_INDEX` au-delà de 65 535 constantes. Même corps que la forme à registre (`goto get_index` / `set_index` : seule la source de la clé change) |
| CONCAT        | ABC    | A=dst, B=première pièce, C=nombre | `R[A]` = le texte de `R[B..B+C-1]` mis bout à bout, en UNE chaîne : une interpolation, ou une chaîne de `+` dont l'opérande le plus à GAUCHE est un littéral chaîne (alors chaque `+` est une concaténation : `ADD` teste la chaîne avant tout). Une chaîne de `+` qui commence par un nombre ne s'aplatit pas (`1 + 2 + "x"` additionne d'abord). Au-delà de 64 pièces, l'accumulateur passe d'une fenêtre à l'autre. Mesuré : `strings` −46 % d'instructions (un internement par chaîne au lieu d'un par résultat partiel) |
| HALT          | —      |                            | arrêt                                            |

## Commentaires : un BLANC, jeté au découpage

Le lexer ne produit **aucun jeton** pour un commentaire, ni pour un bloc `###`. Rien en aval
n'en lit jamais un, et chaque étage qui en voyait passer devait l'enjamber : **59 appels** dans
le parser (`skip_comments`, `consume_opt_comment`), plus un nœud d'AST, `CommentStmt`, dont la
seule fonction était d'être ignoré. Un enjambement oublié ne cassait pas la compilation du
moteur, il cassait l'analyse d'un programme qui plaçait un commentaire à un endroit inhabituel.

Conséquence de langage, **vérifiée sur `lua5.4` avant d'être adoptée** : un commentaire ne
termine plus rien. Une ligne qui finit par un commentaire se prolonge dans la suivante comme un
simple retour à la ligne. C'était le seul endroit du langage où un commentaire changeait le sens
du code — un `return` nu dont la ligne portait un commentaire n'avait pas de valeur de retour,
alors que sans commentaire la ligne suivante devenait sa valeur.

**Et `return` termine son bloc** (`return_stmt`, parser.cpp), comme en Lua : rien ne peut le
suivre, et une instruction écrite après est refusée en nommant le jeton. C'est ce refus qui
supprime l'ambiguïté à la racine plutôt que de l'arbitrer. Lua rend exactement les deux mêmes
réponses (`'end' expected near 'print'`), mesuré.

Gain : **−6,8 %** d'instructions sur un fichier de 3 000 commentaires, −0,5 % sur
`tests/syntax.ol`. Le vrai motif n'est pas là : ce sont les 59 pièges et le nœud inutile.

## Opérande constant à droite (`ADDK`, `LTK`…)

Quand l'opérande DROIT d'un `+ - * % == <> < <= > >=` est un littéral (ou un membre d'enum figé),
le compilateur émet la forme `…K` qui lit `constants[C]` : le littéral ne coûte plus un `LOAD_K`.
Un seul point de décision, `Compiler::const_operand`, appelé par tous les sites qui ont une expression à
droite : `visit(BinaryExpr)`, `compile_into`, les affectations composées (`n += 1`, `self.n += 1`) sur
locale, upvalue, globale ou champ, et les `case` d'un `switch`. Les émetteurs sans expression à confier
(morceaux littéraux d'une chaîne interpolée, borne ouverte d'un intervalle, comparaison enchaînée) gardent
`LOAD_K`. Au-delà de 65 535 constantes le champ C ne peut plus nommer l'index : repli silencieux sur
`LOAD_K` + opcode générique.

- **Droite seulement** : `a + b` n'est pas `b + a` pour une chaîne ou une instance avec `__add`.
- **Un seul corps par opérateur, deux instanciations** : chaque gestionnaire (`BINARY_HANDLER_ADD`…) est
  une macro à un paramètre, l'opérande droit, instanciée pour `op_ADD` (`R[C]`) et pour
  `op_ADDK` (`K[C]`). Le code engendré est identique à celui de deux copies écrites à la
  main (mesuré : mêmes comptes d'instructions, à quelques dizaines près sur 500 millions), donc promotion, débordement, chaînes et
  méta-méthodes sont ceux du chemin à registres sans rien à tenir en accord. `tests/check_const_operands.sh`
  exerce le repli au-delà de 65 535 constantes, sur un programme engendré. `constOperandCheck`
  (`tests/regressions/`) passe à l'identique sur l'ancien binaire et sur le nouveau.
- ⚠ **`MOD`/`MODK` font EXCEPTION : un seul corps, joint par un pointeur** (`operand`, le même que `GET_INDEX`/`SET_INDEX`)
  et non par deux instanciations de macro. La seconde copie coûtait **+1,2 % sur la boucle**, qui n'exécute aucun modulo
  (allocation de registres de `run_goto`). Ne pas « régulariser » `MOD` en `BINARY_HANDLER_MOD`. `DIV`, `IDIV` et `POW`
  n'ont pas de forme `…K` : elle n'a pas été essayée.
- **Mesuré (`bash bench/icount.sh` et les huit autres scripts de `bench/` sous callgrind, instructions
  exécutées, avant → après)** : `fib` −20,4 %, `float` −12,4 %, `objects` −4,3 %, `strings` −3,7 %,
  `classes` −2,5 %, `boucle` −1,9 %, `calls` −1,9 %, `closures` −1,5 %, `map` −1,1 %, `iter` −0,3 %.
  **Une seule hausse : `array` +2,4 %**, alors que ses boucles n'exécutent AUCUN opcode `…K` (bytecode
  identique). Cause ISOLÉE, par callgrind comparant les deux binaires : `Array::set` (appelé par
  `op_SET_INDEX`) n'est plus mis en ligne dans `run_goto` — `run_goto` perd 35,0 M d'instructions et
  l'appel hors ligne en coûte 47,0 M, soit +12,0 M (+12 par écriture indexée, exactement l'écart).
  GCC le dit : `-fopt-info-inline-all` rend « Inlined … Array::set into run_goto » avant et
  « not inlinable … max-inline-insns-single limit reached » après. Ce n'est donc PAS l'allocation de
  registres invoquée pour `LEN` et `SWITCH`, et déplacer les gestionnaires ne pouvait rien y changer
  (essayé : avant `op_HALT`, puis au milieu des opérations binaires). Pourquoi le seuil est atteint
  maintenant, `Array::set` étant inchangé, n'est pas établi.
  **`[[gnu::always_inline]]` sur `Array::set` a été ESSAYÉ puis RETIRÉ, mesure à l'appui** : `array` −3,9 %
  en instructions (−4,7 % en temps, 15 tours), mais **`strings` +2,8 %** (+1,7 % en temps) et `closures`
  +0,4 % (+3,7 % en temps) : callgrind sur `strings` montre une fonction de `std::string` (+70 M) qui
  cesse d'être mise en ligne et `value_to_string_plain` qui perd 25,2 M. Bilan sur les huit scripts :
  +0,4 % d'instructions, donc l'inlining perdu a seulement changé de place. Ne pas refaire sans une
  idée qui ne déplace pas le seuil de GCC.
- **Mesuré en TEMPS (tourniquet, le meilleur temps de chaque binaire, 7 tours ; 21 pour les trois
  petits scripts)** : `fib` −22,6 %, `calls` −13,7 %, `float` −13,6 %, `objects` −8,0 %, `closures` −6,0 %,
  `classes` −2,9 %, `strings` −2,6 %. `array` (+0,5 % sur 21 tours, la hausse de 2,4 % en instructions ne
  se voit pas), `loop` (+3,0 %) et `iter` (−2,1 %) sont dans le bruit : ces scripts durent 0,05 à 0,08 s,
  et `iter` a même affiché +11,9 % sur 7 tours avant de retomber à −2,1 % sur 21. Ne jamais conclure sur
  un script de cette durée avec peu de tours.
- **Choix** : la forme à entier immédiat de 16 bits (`ADDI`, comme Lua) n'a pas été essayée : sa voie
  lente exigerait de reconstruire une `Value` dans un gestionnaire computed-goto, alors que l'index de
  constante réutilise le corps des gestionnaires tel quel et couvre aussi flottants et chaînes.

## Comparaison fusionnée avec son saut (`COND_JUMP`)

La comparaison regardait À L'EXÉCUTION si l'instruction suivante était le `JUMP_IF_FALSE` qui la teste. C'est désormais le
COMPILATEUR qui le dit : `compile_condition` émet `COND_JUMP` derrière une comparaison qu'il vient d'écrire dans un temporaire,
et le chemin rapide (entiers, flottants) saute sans écrire `R[A]`. Les chemins lents (chaînes, méta-méthodes, types mêlés)
écrivent `R[A]` et tombent dans `COND_JUMP`, qui partage le corps de `JUMP_IF_FALSE`. ⚠ **Une condition `and` est compilée
comme DEUX tests**, chaque opérande ayant son propre saut : sans cela `if a < b and c < d` perdait la fusion (`float` +3,4 %).
Une condition qui NOMME une variable (`x = a < b` puis `if x`) garde `JUMP_IF_FALSE` : `x` est relu.
Le résultat part vers DEUX queues (`cmp_true`, `cmp_false`) plutôt qu'une seule alimentée par un booléen. Mesuré contre
l'état d'avant (tourniquet, minimum de 7 à 12 tours) : `fib` −10,9 %, `float` −16,0 %, `strings` −5,0 %, les huit autres
entre −2,6 % et +1,9 %, donc dans le bruit. En instructions, `fib` −8,0 % et `float` −7,9 %, mais `loop` +3,1 % : l'addition
entière y prend une instruction de plus par l'allocation de registres de `run_goto` (corps inchangé). Une queue unique avec
booléen ne coûtait que +1,4 % à `loop`, mais ne gagnait que 1,9 % de temps sur `fib` et 8,4 % sur `float` : le temps a décidé.

## Inlining des fonctions à un seul `return` (compiler.cpp)

Une fonction de premier niveau déclarée UNE fois, dont le corps est un seul `return <expression>` (ni défaut, ni `...`,
ni lambda, ni appel en résultat), est compilée À LA PLACE de chaque appel qui lui passe exactement ses paramètres
(`collect_inlinable`, `inline_target`, `emit_inline`). Une telle fonction ne peut pas être réaffectée (son nom n'est pas
une variable), donc la cible est sûre. La dernière opération du corps écrit directement dans la case cible, et un argument qui est une locale sert lui-même de paramètre, sans copie. Mesuré (`opcost.sh`) : un appel à `return n + 1` passe de 244 à 39 instructions, le coût de l'expression écrite à la main.
⚠ **Quatre invariants** : (1) les noms libres du corps doivent désigner à l'endroit de l'appel ce qu'ils désignaient
dans la fonction, des globales — un local, un `const`, un alias ou une upvalue du même nom laisse l'appel en appel
(`bound_at_site`, qui ne crée pas d'upvalue, au contraire de `resolve_upvalue`) ; (2) un appel inliné est UNE valeur et
ne pose pas `last_results_`, donc `is_multi_value_call` doit le dire à tous les chemins qui lisent ce compte
(destructuration, `return f()`, dernier élément d'un tableau, dernier argument) — un test le vérifie juste après un
appel à trois valeurs, faute de quoi le compte périmé valait 1 et cachait la faute ; (3) le corps garde la LIGNE de son
`return` ; (4) une locale n'est prise en place que si AUCUNE fonction déclarée dans la fonction qui appelle ne la
réaffecte (`closure_writes`, d'après `Stmt::written_names` ; calculé au premier besoin ; au premier niveau, les
fonctions du programme) : une fermeture appelée par le corps pourrait sinon la modifier avant que le paramètre ne soit lu (figé dans `functions.ol` dans une fonction et au
premier niveau, mutations vérifiées). Les candidats et le compte des déclarations viennent du parcours unique de
`CollectGlobalsVisitor`. `check_func_limit.sh` vérifie dans le dump que son dernier appel est bien un `CALL_FUNC`. Les fixtures qui doivent émettre `CALL_FUNC` (`check_dump.sh`, `check_func_limit.sh`) ont un corps de deux
instructions. **Résultat mesuré sur le ZX81** : −0,3 % d'instructions, rien en temps — les accès chauds de son Z80
(`fetch8`, `getHLx`, `memAddr`) ont plusieurs instructions et ne sont pas inlinables sous cette forme.

## Décodage d'une instruction (macro `NEXT`, vm.cpp)

`NEXT()` ne transporte que **le mot de l'instruction** (`_i`) et le champ **A** ; `B`, `C` et
`Bx` sont des macros qui extraient à la demande, dans les seuls gestionnaires qui les emploient.
Les quatre champs étaient décodés d'avance, donc **quatre valeurs vivantes à chaque point de
saut** — et tous les gestionnaires vivant dans une seule fonction (computed-goto), cette
pression saturait l'allocation de registres, au point qu'ajouter un opcode faisait perdre une
case à la boucle (cf. « Table de sauts du `switch` »).

Mesuré, par rapport à l'état d'avant le `switch` : `fib` **−3,7 %**, boucle **−2,8 %**, map
−0,8 % en instructions ; en temps, `fib` −2,9 %, boucle **−7,8 %**, itération −17 %. Le surcoût
de l'opcode `SWITCH` a donc disparu, et les trois repères sont plus rapides qu'avant son ajout.

**Ce réglage a été CHOISI par la mesure, pas deviné.** Quatre variantes essayées : tout à la
demande (`fib` 79,6 M), **A seul d'avance (77,9 M — retenu)**, A et B d'avance (boucle 32,3 M
contre 31,1 M), A et Bx d'avance (32,3 M). Décoder A d'avance gagne parce que c'est le champ
présent dans presque tous les gestionnaires (147 usages, contre 68, 40 et 19) ; en décoder un
deuxième reperd ce que la pression coûte.

⚠ `B`, `C` et `Bx` sont des **macros aux noms très courts**, donc `#undef` à la fin de
`run_goto` — sans quoi une variable nommée `C` écrite plus loin dans le fichier casserait de
façon incompréhensible.

## Table de sauts du `switch`

Un `switch` était une **chaîne de comparaisons** : atteindre la n-ième branche coûtait n
comparaisons. Mesuré sur 200 000 tours et huit branches — 99,8 M d'instructions quand la
PREMIÈRE branche correspond, **284,6 M quand c'est la dernière**, soit **132 instructions par
branche écartée**.

Quand toutes les valeurs des `case` sont des **entiers connus à la compilation**, le compilateur
range les adresses des branches dans `chunk.switch_tables` et émet un seul `SWITCH` : le coût ne
dépend plus de la branche touchée (81,0 M dans les deux cas, et **3,5× plus rapide en temps** sur
2 M de tours : 0,289 s → 0,083 s). Un membre d'enum compte comme un entier connu, ses valeurs
étant figées (cf. « Type enum ») — c'est ce qui fait que la table atteint le `switch` qu'on écrit
vraiment, sur un état ou une sorte de tuile, et non seulement sur des nombres nus.

**UNE seule disposition, et donc un seul émetteur** (`visit(SwitchStmt)`) : la chaîne de
comparaisons, puis les branches, puis le `else`. Ce que la table ajoute est un **préambule** — un
`SWITCH` qui indexe les branches ; sans elle l'exécution tombe simplement dans la chaîne, comme le
`switch` a toujours fait. Il y avait deux compilateurs de `switch` à tenir d'accord sur trois
invariants non locaux (l'ordre des branches, « une valeur répétée appartient à la PREMIÈRE », le
refus du `break`), et la chaîne du chemin rapide comparait à la constante figée au lieu de
l'expression écrite. Mesuré : la table gagne encore **5,4 %** (81,0 M → 76,7 M) parce que les
branches sont désormais contiguës, et la chaîne paie **un saut de plus par exécution** (+0,8 % sur
un `switch` de huit chaînes de caractères) — le prix d'un émetteur au lieu de deux.

**La chaîne est TOUJOURS émise et sert de chemin lent.** Elle n'est pas un reste : un sujet peut
être une instance dont `__eq` décide de la correspondance, et seule la chaîne peut appeler cette
méta-méthode. Vérifié dans les deux sens en comparant les deux binaires — une instance `Num(2)`
atteignait `case 2` avant, et l'atteint toujours ; sans le chemin lent elle tombait dans le
`else`. Un nombre n'y passe jamais, donc le cas rapide ne paie rien.

Trois destinations, et pas une seule : `targets[v - base]` pour un entier de l'intervalle,
`else_addr` pour un nombre hors intervalle ou dans un TROU de l'intervalle (une valeur sans
branche), `other_addr` — la chaîne, qui suit immédiatement le `SWITCH` — pour tout ce qui n'est
pas un nombre. Deux points appris à
la mesure : un sujet FLOTTANT entier doit trouver sa branche (`4 / 2` est un flottant, la division
en produisant toujours un, et l'égalité confond INTEGER et FLOAT — la première version le
renvoyait au `else`), et une valeur répétée dans deux branches appartient à la PREMIÈRE, comme la
chaîne le donnait.

**Repli** (la chaîne seule, sans table) : une valeur non entière, une valeur calculée, un mélange
de types, ou un intervalle de plus de 1024 entrées — `case 1` à côté de `case 1000000` demanderait
un million de cases pour deux branches. L'intervalle se mesure en NON SIGNÉ : deux `case` aux
bornes de l'entier 64 bits font déborder `hi - lo`, et la valeur enroulée passait le test (vérifié :
« cannot create std::vector larger than max_size() »). Le repli est silencieux et correct.

⚠ **Le coût d'un opcode de plus était STRUCTUREL** (il a été SUPPRIMÉ depuis, cf. « Décodage
d'une instruction » — le relevé ci-dessous est celui du jour de l'ajout, et il reste le
protocole à suivre pour attribuer un écart).** La boucle
gagne 600 000 instructions (+1,9 %) alors qu'elle n'exécute jamais un `switch`. Ce n'est pas le
placement du code : les cinq positions essayées donnent le même chiffre à l'instruction près, et
sortir le calcul dans une fonction séparée coûte davantage (+900 000). La preuve est un
**gestionnaire VIDE ajouté à la version d'avant : +900 000 sur la même boucle**, soit plus que le
vrai. La cause est l'allocation de registres de `run_goto`, partagée par tous les gestionnaires
(même mécanisme que pour `LEN`, où déplacer suffisait). En temps : boucle +2,5 %, `fib` +1,6 %,
contre 3,5× sur le `switch`.

## Module `ui` (implémentation)

> API : voir le tutoriel (`docs/views/tutorial.html`, section « Module ui »). Le fonctionnement
> — arbre de menus, navigation, listes, sliders, style — est commenté dans `ui_module.cpp` ;
> ce qui suit est ce que ce fichier ne peut pas dire.

Le moteur appelle le module en trois endroits de sa boucle de rendu, et **l'ordre est le sujet** :

- **`ui_poll()` AVANT `mouse_poll(...)`** : il renvoie true s'il a consommé le clic, et
  `mouse_poll(click_taken)` neutralise alors `pressed`/`released`/`doubleClicked`. C'est
  LA raison d'être d'un module natif plutôt qu'une classe Ollin : une classe ne peut pas
  s'interposer, elle devrait voler les callbacks du script (cf. l'avertissement en tête
  de `joystick.ol` et de `trackball.ol`, qui réclament trois relais chacun).
- **`ui_draw()` APRÈS la COMPOSITION**, dans `render_frame` : l'interface est **indépendante du
  viewport** (décision de l'utilisateur), donc elle se dessine dans les coordonnées de la ZONE,
  par-dessus le champ déjà composé et jusque sur les bandes du letterbox. Elle reste **avant**
  `flush_pending_screenshot`, ce qui la fait capturer par `gfx.screenshot`, et toujours
  après `end3d_internal()`, donc par-dessus la 3D.
- **`ui_reset()` dans `ollin_run` (wasm_main.cpp), PAS dans `gfx_run`** : les widgets
  sont déclarés au niveau du fichier, donc AVANT `gfx.run` — réinitialiser dans
  `gfx_run` les effaçait tous (constaté). Le reset appartient au démarrage d'un
  PROGRAMME, comme `image_reset`/`webcam_reset`.

**Réentrance — un rappel peut déclarer un widget, donc faire `push_back` sur `s_nodes`** :
- **Identités stables, pas de pointeurs** : un handle côté script porte `{slot, gen}`, et `gen`
  est incrémentée à la libération, donc un handle périmé est détecté au lieu de désigner le nœud
  qui a recyclé le slot.
- **`prune_nav()` après toute suppression** : retirer un menu où l'on se trouve laisserait la
  pile de navigation sur un nœud libéré.
- **`ui_reset()` TUE les nœuds sur place, il n'efface pas la table** : vider le vecteur remettait
  chaque slot à la génération 1, et un handle d'avant `ui.clear()` désignait alors le widget qui
  avait pris sa place. Une boucle de dessin interrompue par un getter qui appelle `ui.clear()` relit
  aussi des nœuds morts mais valides — et SAUTE ceux dont `alive` est faux : leur référence est nil,
  et la lire plantait le moteur (`tests/gfx_ui_draw_test.ol`, sous Xvfb). Une déclaration copie ses arguments et résout son menu parent
  APRÈS tout code script (getter, setter, `__str`) : ce code peut agrandir le fichier de registres,
  retirer le parent ou vider l'interface. Rien de cela ne se voit avec le stub (handles inertes) :
  `tests/gfx_ui_test.ol` tourne sous `build-gfx/ollin`, reconstruit par `tests/run.sh` s'il existe.
- Les libellés d'une liste (`value_to_string`, qui peut appeler `__str`) sont calculés **avant**
  toute allocation, et `open_list` revérifie `node_alive` ensuite : ce code Ollin peut avoir
  appelé `ui.clear`.

Autres points, qu'aucun fichier ne porte seul :
- **Ordre figé d'une liste** : une map n'en a pas. Un enum est trié par **valeur** (donc l'ordre
  de déclaration), une map ordinaire par libellé — sans quoi la liste se réordonnerait d'une
  ouverture à l'autre.
- Les libellés s'écrivent avec la police PAR DÉFAUT du moteur (`engine_font_default()`),
  jamais celle que le script a choisie : l'interface garde son apparence quoi que fasse
  le programme. Voir « Polices du moteur ».
- La validation des arguments vit dans `ui_module.h` (`ui_check_*_args`), appelée par le
  module ET par `ui_stub.cpp` : une faute d'appel se voit en natif headless, où tournent
  les tests. Le stub renvoie un **handle inerte** portant les mêmes méthodes, pour qu'un
  script chaînant `ui.menu("x").button(...)` tourne aussi sans graphisme.

## Module `touch` (multitouche, implémentation)

> API : voir le tutoriel (`docs/views/tutorial.html`, section « Module touch »).

raylib ne donne qu'une PHOTOGRAPHIE des contacts à chaque image (`GetTouchPointCount`,
`GetTouchPointId`, `GetTouchPosition`) : aucun événement ne dit lequel vient d'apparaître.
Le module garde donc la liste de l'image précédente et la compare — un identifiant nouveau
donne `pressed`, un identifiant disparu donne `released` (avec sa DERNIÈRE position, celle du
lever n'étant plus lisible), une position changée donne `moved`. C'est tout le module.

**Sans lui, `mouse` ne peut rapporter qu'un doigt** : dans `rcore_web.c`, la position de la
souris n'est recopiée depuis le tactile que `if (pointCount == 1)`, si bien qu'au second
doigt la souris cesse de suivre quoi que ce soit.

**`mouse.released` est déduit de l'ÉTAT du bouton, pas de l'événement.** `IsMouseButtonReleased`
n'arrive JAMAIS quand l'émulation de la souris cesse en pleine pression — ce que fait le
navigateur dès la pose d'un second doigt (`rcore_web.c` ne recopie la position que
`if (pointCount == 1)`). Un appui restait alors sans relâchement, et tout script tenant un état
« bouton enfoncé » (glisser-déposer, tracé, note tenue) le gardait pour toujours ; l'exemple
sonore portait un relais pour le rattraper, désormais retiré. `mouse_poll` compare donc
`s_down` (le script a reçu un `pressed`) à `IsMouseButtonDown`, ce qui couvre du même coup la
perte de focus et tout autre événement manqué, sans énumérer les causes. `mouse_reset` (appelé
dans `ollin_run`) évite qu'un programme neuf hérite d'un bouton enfoncé.
- ⚠ Ce trou N'EST PAS reproductible au harnais : la souris de Playwright est un vrai événement
  souris, pas l'émulation du navigateur, donc l'événement de relâchement y arrive toujours. Ce
  qui est mesuré est indirect — avec la correction, un appui maintenu puis deux doigts posés
  donnent trois notes (RMS 0,149) contre une seule avant (0,087).

**Les rappels de `mouse` ne sont PAS filtrés** (décision explicite de l'utilisateur) : sur un
doigt unique le système émule la souris, donc les deux familles partent et un script qui
déclare les deux reçoit le geste deux fois. Corollaire pour les exemples : écrire chaque
chemin de façon IDEMPOTENTE — dans `sound_demo.ol`, `suivre()` n'agit que si la touche
survolée a changé, ce qui rend le doublon sans effet.

- Table de taille fixe, 8 contacts (`MAX_TOUCH_POINTS` de raylib) ; un neuvième doigt est
  ignoré, comme raylib l'ignore.
- **`touch.pinch(scale, cx, cy)` est DÉRIVÉ de deux contacts**, calculé dans le moteur et non
  par chaque script : c'est le seul zoom d'un téléphone (`mouse.scrolled` rapporte une molette,
  qu'aucun écran tactile n'a). `scale` est un **rapport entre deux frames**, donc il se compose
  par multiplication et ne laisse aucun état au script. Trois pièges sont réglés une fois pour
  toutes : le geste est identifié par la **paire triée** d'identifiants (la couche graphique peut
  échanger ses deux entrées d'une frame à l'autre, ce qui réarmerait la référence à chaque tour) ;
  remplacer un doigt de la paire **réarme** la distance de référence au lieu d'annoncer un saut ;
  et deux doigts au même point sont écartés (`< 1 px`) au lieu d'être divisés, ce qui rendrait un
  facteur de plusieurs centaines. Des doigts immobiles n'appellent rien. Appelé APRÈS les rappels
  par doigt (un script qui suit ses doigts a déjà mis son état à jour), désarmé par `touch_reset`.
  Mesuré au navigateur (événements tactiles synthétiques via CDP) : les rapports se composent
  exactement, et un doigt immobile, un doigt seul ou l'échange d'un doigt de la paire n'appellent
  rien — donc aucun saut.
- **Un pincement n'est pas un glissement** : sous deux doigts le système émule toujours la souris
  avec l'un d'eux, donc un script qui oriente la scène sur `mouse.moved` doit se garder par
  `touch.count() > 1` — sinon la scène tourne pendant qu'on zoome (`iso_camera.ol` le fait).
- **`touch_begin_frame()` AVANT `mouse_poll`, `touch_poll()` après.** Le relevé des contacts
  est une étape de la frame à part entière, et non le début de `touch_poll` : les rappels de
  `mouse` s'exécutent avant, et beaucoup interrogent `touch.count()` pour savoir si le geste
  vient d'un doigt (le système émule la souris sur un doigt unique). Relever dans `touch_poll`
  rendait cette lecture en retard d'une image — un doigt posé y était vu comme « aucun
  contact », l'émulation de la souris s'attribuait le geste, et l'archet de `sound_demo` ne
  suivait plus le doigt (signalé par l'utilisateur, diagnostiqué en affichant à l'écran la
  valeur que le script voyait).
- ⚠ **Un identifiant de contact peut valoir 0, et `0` est FAUX en Ollin.** Toute variable
  qui retient un identifiant se compare donc à `nil` explicitement, jamais par véracité :
  `sound_demo` testait `if pilote then`, et l'archet restait muet sous le premier doigt du
  navigateur. Corollaire pour les tests : un harnais qui n'emploie que les identifiants 1, 2, 3
  ne peut PAS voir ce défaut — il faut exercer l'identifiant 0.
- `touch_poll()` est appelé APRÈS `mouse_poll` dans `run_user_callbacks` ; `touch_reset()`
  dans `ollin_run`, sinon un doigt resté « posé » ferait croire à un geste en cours.
- La liste de référence est recopiée APRÈS les appels au script : un rappel qui lève laisse
  ainsi un état cohérent.
- **La liste de raylib MENT, et le module la filtre.** Deux cas : (1) sur `touchend`, raylib
  ne retire qu'UN contact changé (il sort de sa boucle au premier), alors qu'emscripten lui
  transmet l'UNION de `e.touches` et de `e.changedTouches` — deux doigts levés ensemble
  laissent donc un fantôme ; (2) à la perte de focus, aucun `touchend` n'arrive et tous les
  doigts restent « posés ». Le module écoute donc le navigateur (écouteurs de CAPTURE sur
  `touchstart/move/end/cancel`, plus `blur` et `visibilitychange`).
- **UN relevé par image, UNE traversée de la frontière JavaScript.** Les accesseurs voient ainsi
  exactement ce que les rappels ont vu, et un script qui interroge l'état plusieurs fois par
  image ne paie rien.
- **SENS DU FILTRE — le navigateur prouve un LEVER, il n'autorise pas une pose.** Ne jamais
  l'inverser. Prendre la liste des doigts posés du DOM pour vérité et n'accepter que ce qu'elle
  contient a été livré une première fois, puis **signalé par l'utilisateur sur un vrai
  téléphone** : des contacts encore appuyés étaient perdus, car tout ce que cette liste ignore
  (événement manqué, identifiant renuméroté, focus rapporté à faux le temps d'une barre
  d'adresse) devenait une annulation. Le module tient donc `__ollinTouchGone`, l'ensemble des
  identifiants dont le lever a été VU, et ne retire que ceux-là ; un identifiant en sort dès
  qu'un doigt se repose avec ce numéro (le navigateur les recycle, sinon le doigt suivant
  naîtrait déjà mort) ou dès que raylib cesse de le rapporter. `__ollinTouchHeld` (miroir de
  `e.touches`) ne sert qu'à alimenter le premier lors d'un `blur`, où aucun `touchend` n'arrive.
  Règle générale : un doute laisse le doigt vivant.
  **`IsWindowFocused()` a été retiré du filtre** : il ne suffisait pas (mesuré — une note tenue
  continuait de sonner après un `blur` avec ce seul test) et il coupait des doigts posés sur un
  vrai appareil. La perte de focus se traite là où elle est certaine, dans l'écouteur `blur`.
  ⚠ Le cas (1) est couvert par CONSTRUCTION, pas par mesure : le harnais de test (événements
  tactiles synthétiques via CDP) ne le reproduit pas, raylib y rendant le même compte que le
  navigateur. Ne pas prétendre l'avoir vérifié. La NON-RÉGRESSION, elle, est mesurée : en
  vidant de force les ensembles côté navigateur pendant qu'un doigt est posé, l'ancien filtre
  faisait tomber le son à zéro (RMS 0,0865 → 0) et le nouveau le tient (0,0872 → 0,0861).
- **Piège d'écriture d'un `EM_ASM`** : c'est une MACRO, donc une virgule HORS parenthèses y
  sépare ses arguments — un littéral de tableau `['a', 'b']` ou d'objet `{a: 1, b: 2}` ne
  compile pas. Écrire `'a b'.split(' ')` et poser les champs un par un.
- Testé au navigateur par `Input.dispatchTouchEvent` (CDP) avec deux points simultanés, dans
  un contexte `hasTouch: true` : deux notes mesurées ensemble (do 262 Hz et sol 392 Hz à
  −45 dB, plancher à −156 dB), et RMS nul après le lever. ⚠ Le spectre de l'`AnalyserNode`
  est LISSÉ dans le temps (0,8 par défaut) et garde une traîne : c'est le RMS temporel qui
  prouve l'extinction.

## Module `motion` (orientation et accélération, implémentation)

> API : voir le tutoriel (`docs/views/tutorial.html`, section « Module motion »).

raylib n'a aucune API de capteurs : tout vient du navigateur (`DeviceOrientationEvent`,
`DeviceMotionEvent`), par des `EM_ASM` comme `touch`, avec un relevé par image
(`motion_begin_frame`, avant les rappels) et un stub qui répond `"unsupported"` hors navigateur.
Ce que le code ne dit pas :

- **L'inclinaison se lit dans le vecteur « haut », pas dans les angles bruts.** Le vecteur
  `(-cos b sin g, sin b, cos b cos g)` ne dépend que de `beta` et `gamma`, il est continu là où le
  couple d'angles saute (téléphone à la verticale : `gamma` vaut ±90 et `beta` change de branche),
  et il ne demande aucun signe propre à une plateforme. Le roulis est `asin(-haut.x)` dans le
  repère de l'ÉCRAN : il vaut `sin(angle)` quelle que soit l'inclinaison avant-arrière, ce qu'un
  `atan2` de deux composantes ne donne pas (indéfini à plat, signe inversé au-delà de la verticale).
  Mesuré sous Chromium sur sept poses simulées (volant en portrait et en paysage, plateau, à plat).
- **Les angles sont tournés de `screen.orientation.angle`** (repli `window.orientation`) : sans
  cela, un téléphone en paysage échange ses axes. ⚠ Le SENS de cet angle est supposé (90 = appareil
  tourné de 90° vers la gauche, comme Chrome sur Android) et n'a été vérifié sur aucun appareil
  réel, iOS compris ; le flux de permission d'iOS non plus (simulé par un `requestPermission`
  factice : il n'est appelé qu'au premier geste, `granted` donne `"on"`, `denied` donne `"denied"`).
- **`enable()` enregistre un souhait.** Sous iOS la permission ne s'accepte que depuis un geste :
  les écouteurs de geste sont posés une fois et le premier geste qui suit `enable()` fait la
  demande. `"pending"` dure jusqu'au premier relevé ; un relevé aux angles `null` (navigateur de
  bureau) dit `"unsupported"`, un navigateur qui ne tire rien reste `"pending"`.
- **Pas de vitesse de rotation (résultat négatif mesuré).** Chromium range les axes x, y, z du
  gyroscope dans `alpha`, `beta`, `gamma`, là où la spécification dit z, x, y : les axes d'un taux
  brut ne concordent donc pas d'un navigateur à l'autre. Ne pas l'ajouter sans appareil pour trancher.
- **Tester au navigateur** : `context.grantPermissions(['accelerometer', 'gyroscope',
  'magnetometer'])` est INDISPENSABLE (sans lui les événements partent avec des angles `null`), puis
  `Emulation.setSensorOverrideEnabled` et `setSensorOverrideReadings` (`relative-orientation` avec un
  quaternion, `linear-acceleration` avec xyz) ; `DeviceOrientation.setDeviceOrientationOverride` ne
  donne rien. Un événement ne part qu'à un CHANGEMENT de valeur, et le relevé initial n'est livré
  qu'au premier écouteur de la page — un écouteur de test posé avant celui du module le masque. ⚠
  `print` est muet dans une frame graphique : lire une valeur par `assert(false, …)` en prenant la
  main sur `window.__ollinFrameError`.

## Texte saisi (`keyboard.typed`, `show`, `hide`)

> API : voir le tutoriel (section « The keyboard module »). Le mécanisme et ses raisons sont en tête de
> `docs/lib/pg-text-input.js` ; ce qui suit est ce que ce fichier ne dit pas.

- **Mesuré sur un iPhone** (Safari puis Chrome iOS, par une page d'essai retirée depuis : elle a servi à poser la question à
  l'appareil, et ses relevés sont ce qui suit) : `focus()` n'ouvre le clavier que DANS le geste d'un toucher, or le moteur apprend le toucher à l'image
  suivante ; un élément pris avec `inputmode="none"` dans le toucher, puis passé à `"text"` plus tard, ouvre le clavier ET
  garde le focus. Sans `preventDefault` sur `touchstart`/`touchend` du canvas, le clavier s'ouvrait mais l'élément avait
  perdu le focus, donc la saisie n'allait nulle part. iOS remplace aussi `'` par `‘` dans `beforeinput` (la page le redresse).
- ⚠ **`show()` ne prend JAMAIS le focus lui-même** (constaté sur un iPhone, signalé par l'utilisateur : le clavier ne venait
  qu'au SECOND toucher). Le moteur apprend un toucher à `touchstart`, donc `mouse.pressed` appelle `show()` le doigt encore
  posé, avant que la page puisse armer quoi que ce soit ; un `focus()` pris là est hors du geste et iOS le refuse. La demande
  est retenue, et le `touchend` du même toucher prend le focus avec `inputmode="text"`. Chromium ne distingue pas les deux : le
  test enregistre l'événement en cours (`window.event`) à chaque `focus()` de l'élément, seul moyen de le voir.
- ⚠ **Non vérifié sur Android**, ni l'armement ni le changement d'`inputmode` ; **Safari** n'a été essayé que sur les
  tests simples. L'émulation de Chromium ne dit pas si un vrai clavier apparaît : elle prouve la logique, pas l'appareil.
- **`ui.textField` prend le clavier à son compte** (`ui_editing`, `ui_module.h`) : `keyboard_poll` passe avant `ui_poll`, lui
  remet le texte et les noms de touche (`ui_edit_text`, `ui_edit_key`) et n'appelle NI `typed` NI `pressed` (ni, plus tard, le
  relâchement de ces touches : `s_down` n'est pas posé) ; `isDown` répond faux. Un champ suffit à `wanted` (`ui_wants_text`).
  **Décisions de l'utilisateur** : la variable n'est écrite qu'à la VALIDATION (brouillon dans le module), un toucher ailleurs
  valide ET est consommé, Échap annule ; plier l'interface, changer de menu ou retirer le champ termine l'édition SANS écrire
  (`edit_on_display`, revérifiée à chaque image par `ui_editing`). Piège connu : l'ordre entre texte et touches d'une même image
  est perdu ; un champ traite le TEXTE d'abord (« abc » puis Entrée ne valide pas un brouillon vide), donc « a » puis Retour
  arrière tapés en moins de 16 ms laissent le « a ». `field.edit()` appelé hors d'un toucher n'ouvre pas le clavier d'un téléphone (même raison que
  `show()`). Logique d'édition pure dans `src/ui_text_edit.h` (test unitaire) ; le texte frappé se vérifie au navigateur
  (`tools/test-keyboard-browser.js`), les touches ne s'injectant pas sous Xvfb.
- **Fermer le clavier d'un téléphone (touche ✓ de la barre iOS, balayage) VALIDE le champ** (constaté par l'utilisateur : le clavier
  se fermait mais l'édition continuait). La page ne le sait que par le `blur` de l'élément ; elle le retient (`dismissed`) sauf quand
  `hide()`/`reset()` l'ont provoqué eux-mêmes (`closing`), et `ui_poll` le lit une fois par image (`keyboard_dismissed`).
- **`keyboard.trace([lignes])` et l'exemple « Keyboard diagnostic »** : la page tient un journal des événements du clavier (focus, `blur` et
  qui l'a causé, touches reçues, hauteurs de la fenêtre et de la zone visible) que l'exemple dessine à l'écran. C'est la mesure à
  demander à l'utilisateur avant de raisonner sur ce qu'un clavier de téléphone envoie (leçon de `#/perf`) : « touchez le ✓ puis
  envoyez une capture ».
- **La page FIGE le panneau du canvas tant que l'élément de saisie a le focus** (`freeze`/`thaw`, `pg-text-input.js`) : un clavier
  qui redimensionne la fenêtre faisait rétrécir tout l'écran (la zone de `gfx.fitArea`, ou le canvas remis à l'échelle). Le
  panneau garde la taille qu'il avait au focus, le clavier couvre le bas, et une vraie rotation (`screen.orientation.type`) le
  libère. Mesuré au navigateur en réduisant la fenêtre pendant l'édition, avec et sans `fitArea` ; ⚠ **non vérifié sur un
  appareil** : on ne sait pas si l'iPhone redimensionne la fenêtre ou ne fait que la déplacer, et ce qui rétrécit chez
  l'utilisateur n'a pas été identifié avec certitude.
- **`keyboard.covered()` dit la part du bas du canvas que le clavier cache** (fraction de 0 à 1, calculée par la page : le bas du canvas moins le bas du viewport visuel, `pg-text-input.js`). Le panneau gelé garde sa taille et le clavier en couvre le bas ; un programme qui veut rester visible s'ajuste (l'exemple Oric place l'image et ses touches dans `H * (1 - covered)`). ⚠ **Mesuré seulement avec un faux `visualViewport`** (Chromium, viewport réduit à 55 %) : ce que l'iPhone rapporte à l'ouverture du clavier n'est pas vérifié ; le journal de `keyboard.trace` note `covered=` à chaque redimensionnement, c'est la mesure à demander.
- **L'élément de saisie est en HAUT de la page (`top:0`), pas en bas** : à l'ouverture du clavier iOS fait défiler la page pour amener l'élément pris au-dessus du clavier, et un élément en bas la faisait glisser de quelques lignes à chaque touche (barre rognée en haut, image qui remonte, signalé par l'utilisateur sur l'exemple Circles). ⚠ **Non vérifié sur l'appareil** : Chromium ne défile pas ainsi, donc le correctif est posé sur le raisonnement ; `keyboard.trace` note `top` (le décalage du viewport visuel) à chaque changement de `covered`, c'est la mesure à demander si l'image bouge encore.
- **Une seule source de texte à la fois** : quand l'élément de la page a le focus, le moteur lit son texte et VIDE la file de
  raylib (qui voit les mêmes touches) — lire les deux donnait chaque caractère deux fois (mutation vérifiée : `[xx]`).
- ⚠ **Au harnais, `page.touchscreen.tap` est trop court** : toucher et lever dans la même image, que le moteur ne voit jamais
  (même piège que le clic instantané, cf. « Modules `audio` et `sound` »). Tenir le toucher 150 ms par
  `Input.dispatchTouchEvent`.

## Zone de dessin qui suit l'hôte (`gfx.fitArea`, implémentation)

> API : voir le tutoriel (`gfx.fitArea`, section « Le module window »).

La taille du canvas n'était fixée qu'une fois, à `gfx.canvas` : après une rotation du téléphone
le dessin gardait l'ancienne taille. **Décision de l'utilisateur** : par défaut un programme graphique
**garde l'orientation de départ** (le moteur demande au navigateur de la verrouiller à la création du
canvas), et seul `gfx.fitArea()` libère la rotation et fait suivre la zone. Le moteur la suit à
chaque image (`follow_area`, en tête de `render_frame`). Ce que le code ne dit pas :

- **Le redimensionnement se fait AVANT `BeginTextureMode(s_target)`, jamais pendant.** Il décharge
  puis recrée la texture de rendu : le faire dans `run_user_callbacks`, qui s'exécute cible liée,
  détruirait la cible en cours d'usage. C'est aussi pourquoi le rappel `window.resized` part de là et
  non d'un écouteur DOM. Une taille n'est suivie qu'après être restée stable **une image** : un
  séparateur qu'on glisse la change à presque chaque image, et chaque changement reconstruit la cible
  à la résolution de l'appareil.
- **`resize_area` n'est PAS `gfx.canvas`.** Les deux partagent `set_phys_size`,
  `size_canvas_element`, `create_render_target` et `publish_window_size`, mais `canvas` remet à zéro
  le style, l'éclairage 3D et les ressources de l'hôte, ce qu'un redimensionnement ne doit pas faire.
  Le `texelSize` de FXAA suit la cible (`load_fxaa_shader` le renvoie à chaque appel) : oublié, le lissage
  serait calculé sur l'ancienne taille.
- **Le réglage `fitArea` se remet à faux au DÉMARRAGE DU PROGRAMME (`gfx_program_reset`, appelé par
  `ollin_run`), pas dans `gfx.canvas`.** Le canvas implicite est créé APRÈS `setup()` : un
  `gfx.fitArea()` écrit dans `setup()` y aurait été effacé en silence. Même défaut encore présent
  pour `gfx.antialias`, remis à zéro par `canvas` : à déplacer de la même façon le jour où on y touche.
- **Le verrou d'orientation est un VŒU adressé au navigateur** (`lock_orientation`,
  `screen.orientation.lock(type courant)`), jamais une garantie : Android Chrome ne l'accorde qu'en plein
  écran ou dans une application installée, et iOS Safari n'expose pas `lock()` (même en application posée
  sur l'écran d'accueil). **Là où il est refusé, le moteur garde le canvas ENTIER et DROIT** : mis à
  l'échelle (jamais agrandi) pour tenir dans son panneau et centré, avec des bandes sur les côtés. Décision
  de l'utilisateur : le canvas n'est **jamais tourné** — une première version le tournait pour le garder
  droit dans le repère de l'appareil, et elle a été REJETÉE (le programme apparaissait couché).
  La souris et les contacts n'ont besoin d'AUCUN remappage : Emscripten les lit contre la boîte du canvas
  telle qu'elle est à l'écran (mesuré au navigateur, souris ET toucher, à l'échelle 0,468 : la position
  arrive en pixels du canvas). Un remappage `gfx_screen_map` écrit pour la version qui tournait le canvas
  les faussait ici, et il a été retiré avec elle. Le module `motion` n'a rien à corriger non plus : le canvas
  est droit dans l'écran, donc l'angle d'écran est le bon repère. L'hôte relâche le tout quand le programme
  s'arrête (`releaseProgramHolds`, `lib/pg-run.js`, appelé par `run.js` et par `setRunning(false)` du
  playground), sinon tout le site resterait verrouillé. La section « This window » de `#/perf` affiche l'angle, le type et le résultat d'un
  essai de verrou : c'est la mesure sur l'appareil, à lire avant de raisonner sur ce que Safari accepte.
  ⚠ Les propriétés CSS individuelles `scale`/`translate` ont été essayées : le style calculé et le
  rectangle étaient corrects mais Chromium ne les peignait pas sur ce canvas ; `transform` marche.
  ⚠ Au harnais, `page.screenshot` de Playwright RÉINITIALISE le recouvrement d'orientation : capturer par
  `Page.captureScreenshot` en CDP. L'orientation d'écran émulée ne se change qu'avec
  `Emulation.setDeviceMetricsOverride` ET `setViewportSize` avant lui. Non vérifié sur un appareil réel.
- **L'hôte et le moteur échangent la taille par `window.__ollinRenderW/H`**, le couple que le module
  `window` lisait déjà au démarrage. `publishRenderArea` et `watchRenderArea` (`lib/pg-run.js`, utilisés par
  `playground.js` et `run.js`) le tiennent à jour, ce dernier par un `ResizeObserver` sur `#output-pane`. Ce
  volet n'est correct que tant que la taille de ce panneau ne dépend pas de celle du canvas
  (`overflow: hidden` et flex) ; un panneau à `0 × 0` (caché) est ignoré.
- Mesuré au navigateur (rotation simulée par `setViewportSize` et `Emulation.setDeviceMetricsOverride`) :
  le canvas passe de 800×352 à 400×752 en CSS comme en bitmap, `W`, `H`, `SIZE` et `window.width/height`
  suivent, le rappel part une seule fois, dans le playground comme en plein écran. Non couvert par
  `tests/run.sh` (`gfx` y est nil).

## Modules `audio` et `sound` (implémentation)

> API : voir le tutoriel (`docs/views/tutorial.html`, section « Modules audio et sound »).

Le son se partage en deux modules : `audio` est la SESSION (périphérique, volume général,
pause), `sound` est ce qui SONNE — un oscillateur vivant ou un tampon calculé. Deux modules
et non trois : l'oscillateur est une fabrique de `sound` (`sound.osc`), décision prise pour
garder une surface réduite.

**Ni l'un ni l'autre n'est jamais nil**, contrairement à `gfx` : la génération d'ondes
est un pur calcul, donc l'API entière existe dans un build sans raylib, où seule la sortie
devient muette. C'est ce qui rend la synthèse testable dans le conteneur d'intégration, qui
n'a aucun périphérique (`/dev/snd` absent) — sans quoi les tests ne pourraient vérifier que
des refus.

Le découpage des fichiers suit le patron de `graphics_internal.h` : ce qui SONNE (`sound_module`)
est compilé partout, ce qui touche le périphérique a son stub, et `sound_internal.h` est la
frontière.

**Le rappel audio ne contient JAMAIS de code Ollin.** Il a une échéance de quelques
millisecondes, et la manquer s'entend comme un clic. Conséquences, qui expliquent toute
l'architecture : la forme d'un oscillateur est calculée en C++ (le script ne règle que des
nombres), la formule d'un `sound.generate` est échantillonnée UNE fois sur le fil principal,
le rappel n'alloue rien et ne prend aucun verrou, et les paramètres sont des atomiques lus un
par un. Ils sont en **double** et non en float : `0,01` rangé en float remonte à
`0,009999999776` et ne s'égale plus à lui-même, ce qui trahirait un script relisant ce qu'il
a écrit. Vérifié sans verrou sur les deux cibles (`is_always_lock_free`).

**UN SEUL flux pour toutes les voix**, mélangé par nos soins. Le rappel de raylib ne
transporte aucune donnée utilisateur (sa signature n'a que le tampon et le nombre de trames),
donc un flux par voix exigerait autant de fonctions distinctes ; et le mélangeur unique est
l'endroit où vivent la pause globale et les tampons. Tampon de sortie de 1024 trames (~23 ms)
— au navigateur le mélange partage le fil de la VM (le dos-end miniaudio passe par un
`ScriptProcessorNode`, pas un AudioWorklet : celui-ci réclamerait la mémoire partagée, donc
des en-têtes d'isolation que GitHub Pages ne permet pas de poser), si bien qu'une frame très
lourde s'entend.

**Gain lissé sur 5 ms**, par-dessus l'enveloppe : démarrer ou arrêter une onde carrée d'un
coup produit un clic très audible, et une attaque nulle serait un saut.

**Formes à bande limitée (PolyBLEP)** : une dent de scie ou un créneau calculés directement
sautent entre deux échantillons, et ce saut porte des harmoniques au-delà de Nyquist qui se
REPLIENT en raies inharmoniques — un son métallique, faux, et d'autant plus sensible que la
hauteur glisse (les raies repliées descendent quand la note monte). `poly_blep` arrondit chaque
discontinuité sur la durée d'un échantillon : une seule pour la dent de scie, deux pour le
créneau. **Mesuré** au navigateur sur une dent de scie à 3000 Hz (44,1 kHz), niveau des raies
repliées, aucune n'étant un multiple de 3000 :

| | 20 100 Hz | 17 100 Hz | 14 100 Hz | 11 100 Hz | plancher |
|---|---|---|---|---|---|
| naïf | −41,8 dB | −43,6 | −43,6 | −44,3 | −121,6 |
| PolyBLEP | −51,3 dB | −56,1 | −59,8 | −65,1 | −188,6 |

Le fondamental et les harmoniques utiles ne bougent pas (−23,8 → −24,0 dB), et la correction
est d'autant plus forte que la raie repliée est GRAVE, donc audible. **Le triangle est laissé
direct** : il n'a aucun saut, seulement deux ruptures de pente, et ses harmoniques décroissent
en 1/n² au lieu de 1/n — son repliement est vingt décibels plus bas, et le corriger demanderait
un second polynôme (sur la pente) pour un gain inaudible.

**Enveloppe en FORME FERMÉE** (`adsr_level(e, t, hold)`) et non en machine à états. Ce n'est
pas un choix esthétique : la même fonction sert au mélangeur (temps réel) et au façonnage
d'un tampon (hors ligne), si bien qu'un test lisant les échantillons d'un tampon **valide la
courbe que le mélangeur emploie** — le seul moyen de la contrôler sans carte son. Le
relâchement part du niveau atteint AU MOMENT du lâcher, sinon lâcher pendant l'attaque
sauterait au niveau de maintien.

**`free()` rend une voix explicitement** : sans elle, un script ne pouvait pas créer ses
oscillateurs à la demande — `alloc_voice` reprend la voix arrêtée la plus ancienne, donc tout
handle encore détenu risquait de désigner un slot recyclé (l'erreur est signalée, mais le
programme est cassé). D'où le pool pré-alloué que tout script polyphonique devait écrire, et
que `sound_demo.ol` portait (une trentaine de lignes, supprimées). `free` lâche l'enveloppe
comme `release`, marque le slot inutilisé et périme le handle ; le slot n'est réellement
repris qu'à l'extinction, la recherche de slot libre testant désormais aussi le SON
(`voice_sonne`) — couper net produirait un clic et perdrait la queue de note.

**Recyclage des voix** : 16 voix, 32 tampons, tables de taille FIXE (le fil audio les
parcourt pendant que le script en réclame). Quand la table est pleine, la voix arrêtée la
plus ANCIENNE est reprise — « la première arrêtée » martelait toujours la voix 0, si bien
qu'un oscillateur survivait à vingt créations quand son voisin n'en survivait pas à une. Une
voix qui sonne n'est jamais volée, et `gen` détecte un handle périmé.

**Durée de vie des échantillons d'un tampon** : le mélangeur ne les lit que tant que
`playing` est vrai. Réutiliser un slot exige donc de le taire PUIS d'attendre qu'un bloc de
mélange se soit écoulé — un bloc déjà en cours peut avoir lu `playing` avant qu'on l'éteigne.
Le compteur de blocs (`sound_mix_epoch`) est l'unique point de synchronisation, sans verrou ;
sans sortie, il avance à chaque appel puisque personne ne lit.

**Gain de sortie compensé** : la loi de panoramique de raylib n'est pas unitaire au centre
(`volume × 0,5 × c × (3 − c²)` par canal, soit **0,6875** pour un flux centré). Un volume
demandé à 1 sortait donc à 0,687 — constaté par mesure au navigateur, retrouvé dans
`raudio.c`, puis compensé sur le flux (`SetAudioStreamVolume`). Après correction : crête
1,000 et RMS 0,704 pour un sinus à pleine échelle.

**Un contexte SUSPENDU ne se reprend que depuis le gestionnaire du geste** — règle de Safari
sur iOS, et elle condamne `audio_wake`, qui part de la boucle de rendu : son `resume` implicite
est refusé, définitivement. Signalé par l'utilisateur (« après un rechargement le son ne
fonctionne plus », rien ne le ramène sauf fermer l'onglet). D'où `install_gesture_resume`
(`audio_module.cpp`), un écouteur DOM posé UNE fois par `audio_reset` — donc **avant** le
premier geste, puisqu'à l'ouverture du périphérique ce geste serait déjà perdu — et gardé
ensuite : chaque geste retente la reprise, ce qui couvre indifféremment le contexte né
suspendu et l'interruption iOS (appel entrant, retour d'arrière-plan), sans que le moteur ait
à distinguer les deux.
- **MESURÉ dans les deux sens**, en suspendant le contexte de force comme le fait Safari :
  avant, RMS 0 et trois gestes de plus n'y changeaient rien (contexte `suspended`) ; après, le
  premier geste suffit (RMS 0 → 0,0869, `suspended` → `running`).
- ⚠ **Playwright lance Chrome avec `--autoplay-policy=no-user-gesture-required`**, ce qui
  masque TOUT problème de geste : six scénarios de rechargement y passaient au vert alors que
  le bug était réel. Ajouter `--autoplay-policy=document-user-activation-required` pour un
  navigateur fidèle — et savoir que même ainsi, Chrome tolère ce que Safari refuse : la
  reproduction est passée par la suspension forcée du contexte, pas par le rechargement.

**Ouverture différée au premier geste** (`audio_wake`, appelé depuis `run_user_callbacks`) :
le navigateur refuse de sonner avant une interaction. Le clavier passe par
`keyboard_pressed_any()` — la file d'appuis de raylib est CONSOMMÉE par `keyboard_poll`, donc
la relire ailleurs ne rendrait rien. Corollaire pour les exemples : un son demandé dans
`setup()` ne s'entend pas, et le geste qui ouvre le périphérique ne s'entend pas lui-même.

**Notes nommées** : `sound.note("C#4")` par le tempérament égal. Un nom est accepté partout où
une fréquence l'est, grâce au point de passage unique `sound_check_freq`.

**Piège de test au navigateur** : un clic Playwright instantané s'ouvre et se referme dans la
MÊME frame, et raylib, qui scrute l'entrée une fois par frame, ne le voit jamais. Passer
`{delay: 150}`. Le signal se vérifie en branchant un `AnalyserNode` sur
`window.miniaudio.devices[0].scriptNode` (RMS, crête, fréquence dominante).

**Flux (`sound.stream(rate)` / `Stream(rate)`)** : des échantillons que le SCRIPT produit au fil de l'eau (une puce sonore émulée), sans que le rappel audio n'exécute d'Ollin. Une file à un producteur et un consommateur sans verrou : le fil principal écrit puis publie `head`, le mélangeur lit puis publie `tail`, et **chacun ne touche jamais à ce que l'autre possède**. D'où trois conséquences qu'aucune ligne ne dit : `clear()` est une DEMANDE (`flush_id`, `flush_to`) que le mélangeur exécute à son bloc suivant, et qui ne recule jamais `tail` ; un emplacement ne se réutilise qu'une fois le flux arrêté ET fondu (`idle`, posé aussi pour un flux muet ou à gain NaN) ET, s'il a été DÉMARRÉ depuis sa prise, un bloc écoulé (`Retired`, `sound_block_elapsed`, sound_internal.h) — un emplacement jamais démarré n'attend rien, sans quoi un programme relancé, périphérique ouvert, ne pouvait créer aucun flux avant le bloc suivant ; la même règle vaut pour les tampons (un tampon jamais joué se reprend aussitôt, un tampon joué attend un bloc, ce que `sound_reset` ne respectait pas) ; et **sans mélangeur l'époque ne bouge jamais** (le navigateur avant son premier geste) — attendre l'époque refusait tout flux créé dans `setup()` (constaté : « no stream available »), donc `sound_block_elapsed` répond oui sans sortie. L'API script des flux est dans `sound_stream_api.cpp`, leur mélange dans `sound_stream.cpp`, les tables de formes dans `sound_wave.h` (UNE table pour l'oscillateur vivant et `sound.tone`). Le mélangeur n'attend pas la file pleine pour jouer : il attend 40 ms d'échantillons, et autant de nouveau après avoir manqué (un retard coûte un trou, pas un grésillement à chaque bloc). Rééchantillonnage LINÉAIRE du débit du flux vers 44,1 kHz, sans filtre : un flux riche au-dessus de 22 kHz se replie, au script de le filtrer. Le mélange vit dans `sound_stream.cpp`, compilé partout, pour que `tests/unit/sound_stream_test.cpp` l'exécute sans périphérique. Mesuré au navigateur : un sinus de 440 Hz écrit à 22 050 Hz sort à crête 0,2500 (amplitude 0,5 × volume 0,5), 0 sous-alimentation sur plus de 2 s. ⚠ Au harnais, le geste qui ouvre le périphérique ne doit PAS être un clic si le programme d'essai se lit par `mouse.pressed` + `assert` : la première erreur arrête la boucle, plus rien n'alimente le flux et le signal mesuré est nul — utiliser une touche.

**Hors périmètre, à demander explicitement** : chargement de fichiers (`sound.load`), effets,
enregistrement, spatialisation, synthèse en temps réel pilotée par une formule Ollin DANS le rappel audio (un flux la remplace, en dehors).

## Module `tween` (implémentation)

> API : voir le tutoriel (`docs/views/tutorial.html`, section « Module tween »).

Anime un champ d'objet (ou une variable passée par `ref`) de sa valeur courante vers une
cible, sur une durée, selon une courbe. **Aucune dépendance raylib** → un seul fichier, pas
de stub, et le module tourne à l'identique en natif headless (où les tests le pilotent).

- **Le moteur appelle le module en deux endroits** : `tween_update_all(s_frame_dt)` dans `run_user_callbacks`
  (graphics_module.cpp) **avant** `call_update_if_any()` — `update()` comme `draw()` voient
  donc les valeurs de la frame courante ; `tween_reset()` dans `ollin_run` (wasm_main.cpp)
  à côté de `ui_reset`, sans quoi un tween du programme précédent retiendrait ses objets.
- **Pourquoi natif** : un tween doit avancer à chaque frame ; en bibliothèque Ollin, l'oubli
  d'un `update` dans `draw()` serait le premier bug. `tween_update_all` pose
  `s_engine_driven`, ce qui rend `tween.update` **no-op** côté script — un appel resté dans
  `draw()` doublerait sinon la vitesse.
- **Canal** = UN champ numérique animé (`{holder, ref, key, from_value, to_value}`). Une cible
  structurée (instance de classe : `Color`, un `Vec2` utilisateur) est éclatée en un canal
  par composante commune aux deux instances, si bien que l'avancement ne connaît **que des
  nombres** — aucun type n'est câblé dans le module. Le tween écrit **dans** l'instance
  cible, il ne la remplace pas (pas d'allocation par frame).
- **Valeur de départ lue au DÉMARRAGE** (drapeau `started`), pas à la déclaration : avec un
  `delay`, l'animation part de la valeur qu'a le champ à l'échéance.
- **Écrasement** : un nouveau tween annule les canaux existants visant le même
  `(holder, key)` — l'identité de l'objet est celle du `Map*`. Deux `ref` distincts sur la
  même variable ne sont **pas** reconnus comme identiques (deux maps différentes) : limite
  assumée, documentée dans le tutoriel.
- **Réentrance** — mêmes règles que `ui`, pour la même raison (un rappel peut déclarer un
  tween, donc faire `push_back` sur `s_tweens`) : identités `{slot, gen}` au lieu de
  pointeurs, itération par index, **aucune** référence conservée à travers un appel Ollin
  (les canaux **et la courbe** sont copiés avant les écritures, qui exécutent le setter
  d'une `ref` ou une courbe du script), et rappels de fin **collectés puis appelés après la
  passe**. Un tween né PENDANT une passe (`born_pass == s_pass`) n'y est pas avancé : il
  consommerait un pas de temps antérieur à sa naissance, et le résultat dépendait sinon du
  slot obtenu — au-dessus de l'index courant il était avancé, sur un slot recyclé non.
- `free_tween` vide les canaux et relâche `curve_fn`/`on_done` : sinon le module garderait
  l'objet animé vivant longtemps après la fin de l'animation.
- À la fin, la cible **exacte** est écrite : une courbe à dépassement (`back`, `elastic`) ne
  rend pas 1 en 1, et un arrondi laisserait 0,999.
- **Un tween n'arrondit JAMAIS** (décision de l'utilisateur : le moteur ne décide pas à la place du
  script ; arrondir, si besoin, est l'affaire de qui lit). Il y avait un canal `integral` (départ ET cible
  entiers ⇒ `llround` à chaque pas) : une opacité de `0` à `1` restait à 0 puis sautait à 1, et écrire
  `0.0` n'y changeait rien, car un littéral de valeur entière EST un entier (`num_value`, `typeof(1.0)`
  rend `"int"`). Les BORNES, elles, sont réécrites avec leur type d'origine (`Chan::from_value` /
  `to_value`, par `write_bound`, appelé SEULEMENT aux extrémités : le déduire de la valeur transformerait en
  entier tout échantillon qui tombe pile sur une borne) : un champ animé vers `8` finit entier, et un indice de tableau refuse `8.0` (« array index
  must be integer », vérifié) — écrire toujours un flottant aurait cassé les compteurs utilisés comme indices.
- Les 18 courbes (`tween_curves.h`) sont un tableau `{nom, fonction}` : les noms exposés vivent dans des
  littéraux de chaîne (donc camelCase), les fonctions C++ sont en `snake_case`.
- **Plan de lecture (`repeat([occurrences] [, allerRetour])`)** : `Tw::plan` est un vecteur de
  sens (+1 aller, -1 retour), un élément par parcours, et `seg` l'index courant. Le compte
  répète le vecteur, le second paramètre y ajoute son miroir (vecteur renversé, sens
  inversés) ; sans compte, `endless` fait tourner l'index au lieu de terminer. Deux appels
  **composent** — `repeat(2, true)` = `+1 +1 -1 -1`, `repeat(nil, true).repeat(2)` = `+1 -1 +1 -1`.
  Le compte est reconnu par sa POSITION, pas par son type : un booléen n'est pas un compte
  (`repeat(true)` est refusé) — d'où le `nil` explicite pour « sans fin, avec retour ». UNE seule méthode : ni `yoyo()` ni `loop()`. Un segment de sens -1 interpole
  de `to` vers `from` — les bornes des canaux ne sont JAMAIS relues après le premier
  démarrage, sinon un retour dériverait. Le reliquat de temps passe d'un segment au suivant
  (`elapsed -= dur` dans une boucle `while`), sans quoi une animation courte perdrait une
  fraction de seconde à chaque parcours.
- **Suite d'étapes (`tween.sequence(objet, [étapes])`)** : un tween porte un **vecteur
  de `Step`** (canaux, durée, courbe), et `tween.to`/`tween.value` en créent une d'UNE étape —
  tout le module ne connaît donc qu'un seul chemin, une séquence n'étant pas un cas
  particulier. Clés d'étape en anglais : `to`, `delay`, `curve`, `target` ; toute autre est
  refusée avec la liste, sans quoi un `duration` mal choisi serait ignoré en silence. `delay`
  porte les DEUX rôles — durée quand l'étape a `to`, attente sinon (`Step::is_wait` retient
  ce choix, car une attente sans canal ne doit pas être prise pour une étape vidée par
  `drop_conflicts`). Le plan de lecture s'applique à la SUITE : un segment de sens -1 rejoue
  les étapes en ordre inverse (`step_index`), chacune à l'envers.
  Trois pièges éprouvés, tous corrigés : le drapeau de démarrage est **par étape** (global, il
  relisait les bornes en marche arrière et le retour n'allait nulle part) ; une étape franchie
  en un seul pas de temps doit être **démarrée puis posée** à son extrémité (`start_step`
  + `settle_step_end`), sinon ses bornes restent celles lues à la construction ; et la
  dernière étape du dernier segment sort de la boucle **sans soustraire** sa durée — c'est ce
  dépassement qui signifie « terminé », le soustraire faisait réécrire la valeur de départ.
  `progress` intègre le TEMPS des étapes franchies, pas leur nombre : des durées inégales
  donneraient sinon une progression qui saute.
- **Hors périmètre** (à demander explicitement) : `then`, `wait` comme méthode, chemins et
  splines, vitesse globale, délai entre répétitions, rappel par tour.

## Coroutines (implémentation)

> API : voir le tutoriel (`docs/views/tutorial.html`, section « Coroutines and yield »). Module `coroutine` (`create`, `resume`,
> `status`, `running`, `isYieldable`) + mot-clé `yield`.

**Sans pile du processeur, comme Lua** : une coroutine n'a que ce que la VM garde déjà dans des membres — fichier de registres, pile de
cadres, gestionnaires `try` ouverts, `ip`. Reprendre = **échanger** ces membres
avec ceux de la VM (`swap_exec_state`, des échanges de pointeurs de vecteurs), suspendre = les rendre. L'échange est SYMÉTRIQUE : pendant
qu'elle tourne, `Coroutine::st` tient l'état de **celui qui l'a reprise**, ce qui fait une seule fonction pour les deux sens. Même
comportement en natif et en WASM, aucun Asyncify. ⚠ **Tout morceau d'état d'exécution ajouté à la VM s'ajoute à `CoState` ET à
`swap_exec_state`** — rien ne le vérifie ; `CoState` est `friend` de `VM` pour nommer ses types privés (`Frame`, `Handler`).

- **`yield` sort de `run_goto` par un DRAPEAU, pas par une exception** : le builtin `__yield` lève `yield_pending_` ; les deux sites de
  `run_goto` qui appellent un builtin (`call_dyn_common` et `CALL_METHOD`) le testent au retour de l'appel et font `return`, ce qui rend la
  main à `resume_coroutine`. Rien ne dépend de la fin normale d'un appel natif après lui (`NEXT()` et l'`ip` déjà avancé), donc l'état
  est cohérent à cet instant. À la reprise, les valeurs du `resume` sont écrites dans les cases de résultat du `yield`
  (`yield_base`/`yield_cap`, relevés dans le `CallCtx`), `last_results_` est posé, et `run_goto(0)` repart à `ip` (son prologue relit
  `base`/`R` de la pile courante). Une coroutine s'exécute dans un `run_goto` imbriqué de plancher 0 sur SA pile.
  **Résultat négatif mesuré : la première version sortait par une exception C++** (aucun test dans les sites d'appel) et coûtait
  **3,3 µs l'aller-retour** (~36 000 instructions, 95 % dans le déroulement de la pile par libgcc) : 1 000 coroutines reprises par
  image mangeaient 3,8 ms de l'image. Le drapeau : **0,1 µs** (200 000 allers-retours en 0,019 s), pour un test d'un octet après un appel
  natif, que `-fira-region=one` rend indifférent (les dix scripts de `bench/` restent à moins de 0,6 % d'instructions).
- **Refus à travers un natif** : `native_nest_` compte les `run_goto` qu'un natif a ouverts (`run_nested`, dans `call_value_multi` et
  `invoke_str`) ; chaque `resume` le met à zéro pour la coroutine et le rétablit ; un `yield` n'est permis qu'à zéro (et si l'appel vient du fichier de registres : `ctx.regs_base >= 0`). La pile du
  processeur de ces `run_goto` ne peut pas être suspendue. Une erreur claire plutôt qu'un plantage.
- **Chaque coroutine a son fichier de registres de 1024 cases, réservé à son premier `resume` et jamais réalloué** (même invariant que le
  principal : `R` de `run_goto` et les upvalues ouvertes y pointent ; une coroutine jamais lancée ne coûte rien). `grow_regs_slow` choisit le plafond selon `current_co_` ; le message nomme le plafond, en littéral (`to_string` y déplaçait l'inlining de `run_goto`).
- **Un upvalue ouvert nomme SON fichier** (`Upvalue::file`) : `GET_UPVAL`/`SET_UPVAL`/`close_upvals` lisent `uv->file[frame_base +
  reg_idx]`, plus `regs[…]` de la VM, qui est celui de la coroutine qui tourne et pas forcément de celle qui possède la variable
  (une locale du programme capturée par le corps d'une coroutine, ou une fermeture née dans une coroutine appelée dehors).
  `~Coroutine` (par `CoState::discard`) **ferme d'abord les upvalues ouvertes** de ses cadres : une fermeture peut survivre à la coroutine et pointerait
  dans un fichier libéré (figé dans `tests/regressions/modules/coroutine.ol`, vérifié sous valgrind).
  ⚠ **Résultat négatif mesuré : un pointeur `slot` à la Lua** (`closed ⇔ slot == &val`, `GET_UPVAL` réduit à `*uv->slot`) simplifie le code
  mais coûte **+2,3 % à +4,7 %** d'instructions (fib, boucle, tableau, flottants) : l'allocation de registres déversait `R`. Le
  pointeur de fichier garde la forme des gestionnaires (+0,15 % fib, +1,2 % boucle avant le correctif ci-dessous). Ne pas refaire.
- **`-fira-region=one` sur `vm.cpp` (GCC, CMakeLists.txt)** : l'allocateur de registres par défaut est BISTABLE sur `run_goto` — ajouter
  ou retirer du code dans un gestionnaire QUELCONQUE, même loin du chemin chaud, fait déverser `R` (un `mov` de la pile dans chaque
  gestionnaire, repéré en désassemblant les instructions chaudes d'`icount` : `[rbp-N]` au lieu de `r15`). Quatre variantes de
  placement, de forme (`tmp` + `std::move`), de sortie en ligne n'y changeaient rien ; seule l'option rend le résultat indifférent au
  contenu des gestionnaires. Avec elle, les dix scripts de `bench/` sont à ±0,6 % d'instructions d'avant les coroutines (`fib` −0,3 %,
  `closures` −0,5 %), contre +2 à +3,8 % sans. Les relevés de `docs/data/icount-history.json` d'avant ne la portaient pas.
  Le code des coroutines est dans `coroutine.cpp`, hors de la boucle : le temps de `closures` y avait gagné +7 % sans changement
  d'instructions tant qu'il vivait dans `vm.cpp` (placement).
- **`-maccumulate-outgoing-args` sur `vm.cpp` (GCC x86-64, CMakeLists.txt)** : `run_goto` avait `rbp` comme POINTEUR DE CADRE, donc cinq registres préservés au lieu de six, ce qui renvoyait des valeurs du dispatch sur la pile. La cause n'est ni la canari de pile, ni `-fomit-frame-pointer` (sans effet), ni les objets `RetBuf` : ce sont les appels à plus de six arguments (`push_frame` en a sept avec `this`), que GCC empile par `push` et qui font varier `rsp`. L'option réserve la zone une fois dans le prologue. Mesuré sur les dix scripts de `bench/` (instructions, contre le moteur d'avant) : de −0,7 % (`strings`) à −5,4 % (`fib`), `loop` −2,6 %, `calls` −4,3 %, `float` −3,1 % ; en temps (minimum de 15 passes alternées) `fib` −9,8 %, `loop` −12,6 %, `calls` −7,3 %. **Le WASM n'en profite pas** (Clang n'a pas ce pointeur de cadre) ; les relevés de `icount-history.json` d'avant ne sont pas comparables. Résultats négatifs mesurés au passage, à ne pas refaire : (1) un **chemin court dans `CALL_METHOD`** (`push_plain_frame` et pas de copie du callee) gagne 5 à 9 % sur un appel de méthode mais fait monter `fib`, `loop` et `calls` de 1,2 à 1,6 % en instructions, par un simple `mov` de plus dans le gestionnaire de l'addition : l'allocation de registres bascule, et ni le déplacement du gestionnaire, ni sa sortie en fonction (`noinline`, `noipa`), ni neuf réglages GCC ne l'ont supprimé ; (2) **`-fcf-protection=none`** retire les `endbr64` (−2 % d'instructions) mais ne change PAS le temps, c'est un artefact de mesure du GCC d'Ubuntu ; (3) **la taille du code n'influe pas sur les comptes** (1, 4 ou 32 `nop` dans un gestionnaire jamais exécuté : aucun écart), seul son contenu pèse sur l'allocation ; (4) **`ip` en variable locale** : sans le registre libéré, GCC le renvoyait sur la pile (`loop` +7,5 %) ; avec lui, le gain n'est que de 1 à 2 % sur `fib` et `calls`.
- **Erreurs** : une erreur non rattrapée tue la coroutine (`dead`, upvalues fermées, registres libérés) et se propage au `resume`, rattrapable
  par `try`. Une valeur LANCÉE sans gestionnaire dans la coroutine part en `OllinThrow` vers le résolveur (qui a peut-être un
  gestionnaire) ; hors coroutine, un `throw` sans gestionnaire reste « unhandled exception » et ce n'est qu'au `run_goto` du programme
  que l'`OllinThrow` restant devient une `OllinError` (ligne = celle du `resume`, pas du `throw`).
- **`yield` est désucré par le parseur** (`yield_expr`, appelée par `expr()` seul) en un `CallExpr` du builtin interne `__yield`, comme `ref` :
  ni nœud d'AST, ni opcode, ni ligne dans le compilateur. Les valeurs sont **celles de la MÊME ligne** (`starts_value`) : les fins de
  ligne ne sont pas des jetons, donc après un `yield` nu la ligne suivante est l'instruction suivante. C'est la seule règle du langage
  où la ligne d'un jeton compte. `yield` est une expression entière, jamais un opérande (`1 + yield` est refusé).
- **Toutes les valeurs, quel que soit le cadre appelant** : un builtin n'écrit normalement que `result_cap` valeurs (le budget de registres du
  cadre, quelques-unes pour une petite fonction) ; `resume` et la reprise d'un `yield` rendent autant de valeurs qu'on leur en donne, donc
  `CallCtx::reserve_results` fait la place (agrandir le fichier de registres). Sans cela
  `return coroutine.resume(c)` perdait des valeurs en silence dans une petite fonction (reproduit par la revue).
- **Imbrication bornée à 100 (`k_max_co_depth`)** : chaque `resume` dans un `resume` est un `run_goto` sur la pile du processeur (~1,3 Ko en
  natif), que le fichier de registres propre à chaque coroutine ne borne pas — une chaîne sans fin faisait planter le moteur.
  ⚠ **WASM : la pile C par défaut d'emscripten est de 64 Ko et 30 niveaux la dépassaient (l'onglet plante, sans message)** :
  `-sSTACK_SIZE=1048576` dans CMakeLists.txt. Mesuré au navigateur : 99 niveaux, puis l'erreur au 101ᵉ, et des rappels de `map` imbriqués.
- **Fuites** : comme les maps, une coroutine qui se référence elle-même (par ses locales) n'est jamais libérée (comptage de références,
  pas de ramasse-miettes).
- **Hors périmètre, à demander** : `coroutine.wrap` (un builtin ne porte aucune donnée : il faudrait rendre une valeur coroutine
  APPELABLE, donc un test de plus dans `call_dyn_common`, chemin chaud), les pseudo-méthodes `co.resume()`/`co.status()`, `for … in` sur
  une coroutine, la cession à travers `array.map`/`sort`/`__str`, la capacité des registres réglable.

## Modules `https` et `json` (implémentation)

> API : voir le tutoriel (`docs/views/tutorial.html`, sections « The https module » et « The json module »).

**Décision de l'utilisateur : WASM d'abord.** `https` n'a qu'un moteur réel, le `fetch()` du navigateur ; tout build
natif a un moteur « stub » qui répond `"unsupported"` (le module n'est jamais nil, comme `motion`). Le natif réel
n'est PAS écrit, et le choix reste ouvert : libcurl (une API pour toutes les plateformes, mais moteur TLS et
certificats à régler par plateforme), les API du système (zéro dépendance, un moteur par plateforme), ou mbedTLS avec
un client HTTP écrit à la main — dans ce dernier cas **il faut embarquer et tenir à jour les certificats racines**, une
bibliothèque TLS portable ne lisant pas le magasin du système. Les en-têtes de libcurl ne sont pas installés dans le
conteneur, et GitHub y est bloqué (pas de `FetchContent`).

- **Frontière** : `https_module.cpp` (arguments, requêtes en cours, rappels) ne connaît que `https_internal.h` ;
  `https_engine_web.cpp` (EM_ASM) et `https_engine_stub.cpp` sont les deux moteurs, choisis par les listes de sources
  de `CMakeLists.txt` (quatre endroits : deux WASM, deux natifs).
- **Un programme sans `draw()` ne reçoit JAMAIS de réponse** : les rappels sont livrés par `https_poll()`, appelé
  dans `run_user_callbacks` avant `update()`. Sans boucle d'images (test, natif sans écran), le script appelle
  `https.update()` lui-même ; ce n'est un no-op que lorsque le moteur livre déjà (même règle que `tween.update`).
- **Une réponse n'est acceptée que si sa requête est encore dans `pending`** (côté JS) : annuler ou réinitialiser
  retire l'entrée d'abord, donc une réponse tardive ne trouve personne. `https_reset()` (dans `ollin_run`) en dépend,
  et les identifiants ne sont jamais réutilisés. Les poignées sont `{slot, gen}`, comme `tween` et `ui`.
- **Les identifiants d'un EM_ASM** : le bloc est un argument de macro, donc ni littéral d'objet ni `var a = 1, b = 2`
  au niveau supérieur (cf. « Module `touch` »). Les chaînes passent en UTF-8 par `TextEncoder` avec leur longueur : un
  corps peut contenir un NUL.
- **Pas de cookies** (`credentials: 'omit'`), `redirect: 'follow'`, un délai par `AbortController`. CORS est la règle
  du navigateur : un serveur qui ne l'autorise pas donne `error` et rien d'autre.
- **`json`** : un `null` d'un objet n'est pas rangé (une map ne tient pas de nil), celui d'un tableau garde sa place ;
  les clés de `stringify` sont triées (une map n'a pas d'ordre) ; un entier sans fraction ni exposant reste entier.
  Un littéral de chaîne du langage ne peut pas contenir `"` (aucune échappe hors `\{`) : les tests écrivent `'` puis
  remplacent.
- **Vérifié** : `tests/regressions/modules/{https,json}.ol` (moteur stub, sans réseau) et, au navigateur, contre un
  vrai serveur HTTPS à certificat auto-signé : `NODE_PATH=$(npm root -g) node tools/test-https-browser.js` (CORS refusé,
  404, redirection, délai, en-tête personnalisé avec requête de pré-vérification, corps de 3 Mo, annulation, requête
  lancée depuis un rappel). ⚠ **Open-Meteo n'a JAMAIS été joint** : pas de réseau ici. L'exemple `weather/` est vérifié
  sur des réponses fabriquées d'après la documentation du service, et le CORS du service est supposé.
- ⚠ **`Playwright route.fulfill` contourne CORS** : un test par `page.route` ne peut pas prouver qu'une réponse sans
  en-tête CORS est refusée ; il faut un vrai serveur (ce qu'est le script ci-dessus).

## Module `file` (implémentation)

> API : voir le tutoriel (section « The file module »). `file.read(nom)` rend un tableau d'entiers 0..255 (indexé à partir de 1), `file.exists(nom)` un booléen.

- **Aucun plafond de taille (décision de l'utilisateur)**, donc 16 octets de mémoire par octet lu (une `Value` par élément). Un type « tampon d'octets » a été écarté : il toucherait aux tags de `Value`, au hachage, à l'égalité et à l'affichage, pour un gain nul à l'échelle d'une ROM de 64 Ko.
- Sans raylib, donc testé en natif (`tests/regressions/modules/file.ol`, avec ses fixtures `file_*.bin` posées à côté : une ressource se cherche à côté du programme). Les octets préchargés par l'hôte (`preloadFile`) l'emportent sur le disque ; la table est vidée avec celles des images et des modèles par `resetResources` (un seul appel de l'hôte) au début de `loadProjectIntoRuntime`, sinon un programme lirait ce que le précédent a reçu : les octets préchargés d'images et de modèles survivaient eux aussi d'un programme à l'autre, seul le cache GPU des modèles étant vidé au `gfx.canvas` (mutation vérifiée : sans l'appel, `test-file-browser.js` échoue sur les trois).
- ⚠ **Au navigateur, un fichier n'arrive que s'il est reconnu par son NOM** (`findAssets` : une chaîne du code finissant par `.bin`, `.rom`, `.dat`, `.tap`, `.p` ou `.sna`) ou s'il est une ressource du projet. Un nom construit à l'exécution n'est pas téléchargé d'avance, mais LU À LA DEMANDE pour un exemple : le moteur web appelle `window.__ollinFetchFile(nom)` (posé par `installFileFetcher`, `lib/pg-run.js`, au préchargement) qui fait une requête SYNCHRONE à côté du programme, puis garde les octets (`file_module.cpp`) — c'est ce qui permet à une bibliothèque de centaines de ROMs (ColecoVision) de ne pas être envoyée en bloc à chaque démarrage. Un projet du playground n'a pas ce recours (ses fichiers sont ses ressources), et un fork d'exemple n'emporte pas ces fichiers. Gardé par `tools/test-file-browser.js`. Images et modèles vont dans les registres d'`image` et de `gfx.model` : `file.read` ne les lit pas sur le web, alors qu'en natif il lit n'importe quel fichier.
- ⚠ **`pullProject` décide par le RÔLE, pas par l'extension** : seuls les `.ol` et le manifeste sont des fichiers de projet (le playground impose le suffixe `.ol`), tout le reste est une ressource, `level.txt` comme `a.bin`. L'ancien code ne reconnaissait que six formats d'image et décodait le reste en UTF-8, ce qui altérait aussi les modèles `.glb` ; une première correction par liste de textes (`txt`, `json`, `md`) rendait fichier une ressource de ce nom, que `file.read` ne voyait plus (reproduit par `tools/test-github-roundtrip.js`, qui échoue sur l'une et l'autre). Une liste de binaires corromprait chaque format oublié.
- ⚠ **Tout lancement vide d'abord le moteur par `loadProjectIntoRuntime(ollin, null)`**, y compris les exemples du tutoriel (`tutorial.js`) : sans cela leur programme voit les sources et les fichiers de données du projet lancé juste avant (le moteur WASM est partagé). Reproduit au navigateur, échec sans l'appel.

## Polices du moteur (`engine_font.h`)

Registre de polices **embarquées**, désignées par un nom : `"sans"` (Liberation Sans,
défaut), `"mono"` (Liberation Mono) et `"pixel"` (la police intégrée de raylib, sans
atlas). Aucun fichier à trouver à l'exécution, aucune option de build → même rendu sur
toutes les cibles, WASM compris (les deux atlas SDF pèsent environ 80 Ko de plus dans le `.wasm` que les anciens atlas de couverture).

- Les atlas `src/modules/font_sans.h` / `font_mono.h` sont **générés** par
  `ExportFontAsCode` (raylib) via `tools/gen_ui_font.cpp` — lancé à la main, PAS par le
  build : `xvfb-run -a gen_ui_font <police.ttf> <taille> <nom>` (mode d'emploi complet en
  tête de l'outil). 48 px, ASCII + accents français, SIL OFL 1.1.
- **`"sans"` et `"mono"` sont des CHAMPS DE DISTANCE signés (SDF), pas des atlas de couverture** :
  chaque texel dit sa distance au contour, et `src/shaders/sdf.frag` redessine un bord net à toute
  taille. Un atlas de couverture à 32 px étiré dix fois (un grand chiffre sur un téléphone de densité 3,
  la texture de rendu étant à la résolution de l'appareil) donnait un texte FLOU — signalé par
  l'utilisateur sur une calculatrice. ⚠ **Tout texte passe par `engine_draw_text`**, jamais par
  `DrawTextEx` : sans le shader, un SDF s'affiche en silhouettes épaisses et floues. Les rectangles de
  glyphes SDF portent une marge de 4 px de l'atlas (`SDF_MARGIN`) que `engine_font_ascent` retire, sinon
  la ligne de base descend. Mesuré (`tests/gfx_graphics_test.ol`, scène E) : un « H » de 70 px a un
  bord d'un pixel et ses montants restent à 255. `"pixel"` reste un bitmap, sans shader.
  ⚠ **Le shader reste LIÉ entre deux textes** (le mécanisme et sa règle : `engine_text_run_end`,
  engine_font.h, et `with_area` / `with_area_text_safe`, graphics_internal.h). **Pourquoi** : à un vidage de
  lot par texte, 100 cases rectangle + texte coûtaient 1,7 fois plus (mesuré au navigateur, rendu
  logiciel : 202 images en 6 s contre 342 pour la police bitmap ; 268 une fois le shader gardé). **La
  sûreté tient au défaut** : tout ce qui n'est pas déclaré sûr ferme, donc oublier une fonction ne coûte que
  de la vitesse. ⚠ **`translate`, `rotate*`, `scale` et `resetTransform` ferment, même dans un `push`** :
  hors d'un `push` ils modifient la matrice de vue, que rlgl applique au VIDAGE du lot, et un texte encore
  en attente se déplacerait avec elle (reproduit : un « A » écrit avant un `translate(60, 0)` sortait 60 px
  plus loin). Dans un `push` ils s'appliquent à la soumission et pourraient rester ouverts, mais cela
  demande un compteur de profondeur à garder juste (surcompter est le sens dangereux : remise à zéro à
  chaque image et à `begin3d`/`end3d`) — non fait. Les FORMES ont déjà ce défaut sans texte (un `rect`, un
  `translate` nu, un `rect` : le premier bouge aussi) ; non corrigé, hors du sujet. Gardé par les scènes B
  et F de `tests/gfx_graphics_test.ol`.
- `engine_font(idx)` charge l'atlas au PREMIER usage : le construire crée une texture,
  donc exige un contexte graphique, absent quand les widgets sont déclarés. Repli sur
  `GetFontDefault()` en cas d'échec. Filtre BILINEAR, l'atlas étant le plus souvent réduit.
- `engine_font_reset()` (appelé dans `ollin_run`, comme `ui_reset`) oublie les polices
  **sans les décharger** : leurs textures appartiennent au contexte du programme
  précédent, déjà détruit.
- Côté langage, la police est un **état de style** comme `fontSize` : `s_font_idx` est
  sauvegardé par `capture_style`/`restore_style` et remis au défaut par `reset_styles`.
  `gfx.font([nom])` le pilote et renvoie le nom courant ; `gfx.measureText(valeur)`
  mesure avec la police ET la taille courantes (deux valeurs, via `ctx.set_result`).
- **Un argument texte se convertit ou se refuse, jamais ne s'ignore.** La conversion est
  réservée à ce que le moteur DESSINE — `gfx.text` et `gfx.measureText`, par
  `drawn_text` (graphics_module.cpp), donc `value_to_string` et la méta-méthode `__str` comme
  `print`. **Partout ailleurs la chaîne est obligatoire** : un titre de fenêtre ou un message
  d'`assert` est écrit par l'auteur, un nombre y est une faute et non un raccourci (une valeur
  s'y insère par interpolation, `"level {n}"`), et un identifiant — police, mode de fusion,
  sorte de lumière, nom de touche, clé de `data` — n'a aucun sens en nombre. Le troisième
  comportement, remplacer en SILENCE par un défaut, était le pire des trois et a été éliminé :
  `gfx.text(score, x, y)` ne dessinait rien, un titre non-chaîne devenait « Ollin »,
  `blendMode(nil)` retombait sur `alpha`, `light(1, …)` allumait une directionnelle, et
  `assert(false, 42)` perdait son message.
- **Le type du message d'`assert` est vérifié même quand l'assertion TIENT** : le contrôler
  seulement à l'échec cacherait la faute jusqu'au jour où l'assertion casse. Figé dans
  `test_errors.sh` (les deux refus) et dans `tests/regressions/` (un message chaîne remonte
  intact, l'absence de message donne « assertion failed »).
- **`gfx.text` accepte TOUTE valeur**, convertie par `value_to_string` — donc comme
  `print`, méta-méthode `__str` comprise. Auparavant un non-string devenait la chaîne vide :
  `gfx.text(score, x, y)` ne dessinait rien, sans erreur ni diagnostic. `measureText` fait la
  même conversion, sinon on pourrait écrire un nombre sans jamais pouvoir le centrer (vérifié :
  mêmes largeur et hauteur pour `42` et `"42"`, pour une instance et son `__str`).
  ⚠ **La géométrie est lue AVANT la conversion** : `__str` est du code Ollin, son appel peut
  redimensionner le fichier de registres, et `ctx.args` serait alors pendant. La conversion vient
  aussi APRÈS le test de police, pour qu'un `__str` ne s'exécute pas quand il n'y a rien à dessiner.
  Non couvert par `tests/run.sh` (gfx y est nil) : mesuré sous Xvfb avec `build-gfx/ollin`.
- `tests/check_naming.sh` **exclut** `font_sans.h`/`font_mono.h` : les identifiants d'un
  fichier généré sont ceux de l'outil, et une correction serait effacée à la génération
  suivante.

## Orientation verticale d'une image (`image_module.cpp`)

Une texture n'est retournée que si son contenu a été écrit **par RENDU** dans le framebuffer
(OpenGL range alors ses lignes de bas en haut). `TexHandle::gpu_flipped` porte ce fait : vrai
depuis `image.beginDraw`, faux dès qu'un `UpdateTexture` recopie l'ombre CPU. Le drapeau ne se
remet à zéro qu'en **un seul point**, `upload_cpu` — l'unique endroit où l'ombre CPU atteint la
texture —, si bien qu'un futur chemin d'écriture qui passe par lui est correct sans qu'on y pense. C'est ce drapeau, et non `is_render`, que lisent `image.draw` et
`image_draw_sprite`. Auparavant TOUTE texture de rendu était retournée au dessin, si bien qu'un
motif rempli côté processeur s'affichait à l'envers — constaté sur les boucliers d'`invaders.ol`,
et vérifié dans les deux sens : une image peinte par rendu garde son sens, un aller-retour
`beginPixels`/`endPixels` après un rendu aussi (la relecture `LoadImageFromTexture` est retournée
quand `gpu_flipped`, pour que l'ombre CPU reste de haut en bas).

**Le chemin 3D le sait aussi, et depuis la TEXTURE et non depuis le handle** : `image_gl_flipped(id_GL)`
répond « ces lignes sont de bas en haut » pour une texture qui est l'une des nôtres. Le sens voyage
ainsi avec la texture, si bien que la texture propre à un modèle (chargée d'un fichier) répond non
d'elle-même, sans que `push_instance` ait un paramètre de plus. Un bucket retient la réponse (sa clé
étant déjà `(maillage, texture)`), `lit_draw_instanced` pose l'uniforme `uFlipV` par DESSIN, et le
fragment retourne la coordonnée V — sur le `auv` FINAL du chemin d'atlas, pas sur la tuile, sinon la
cellule ne suivrait pas. `abs(uFlipV - v)` évite une branche.
Avant, une image peinte par `beginDraw` posée en texture 3D était renversée en silence. **Mesuré
sous Xvfb** : deux plans côte à côte, la même image construite côté processeur d'un côté et peinte
par rendu de l'autre — les deux moitiés de couleur étaient inversées entre les deux plans, elles
sont maintenant identiques. Et le rendu du Rubik (texture de fichier) comme celui d'un atlas de
tuiles sont **inchangés à l'octet**, `uFlipV` valant 0 : `abs(0 - v)` est exactement `v`.

## `image.beginDraw` DANS `draw()` (un bloc de rendu imbriqué dans la trame)

Raylib ne sait pas imbriquer `BeginTextureMode` : `EndTextureMode` rend la main à l'ÉCRAN, pas à la cible qui était liée, et il
repositionne le pointeur de matrice courante de rlgl sur la modelview. Un programme qui tient une image en cache et la met à jour
depuis `draw()` (l'émulateur Oric) voyait donc, à chaque image mise à jour, le reste de la trame dessiné sur l'écran puis recouvert par
la composition : un clignotement noir. `img_end` rend maintenant la cible de la trame (`gfx_frame_target_bound`,
`gfx_resume_frame_target`, graphics_internal.h) avec la modelview d'avant, et rétablit le pointeur par un `rlPushMatrix`/`rlPopMatrix`
— sans cela, un `gfx.pop` suivant restaurait la mauvaise matrice et la translation du `push` s'accumulait d'une trame à l'autre
(tout disparaissait hors de l'écran). Gardé par `tests/gfx_image_frame_test.ol` (Xvfb) ; invisible au harnais de capture ordinaire :
c'est une mesure des trames, pas une capture, qui l'a montré (cf. l'échantillonnage par `requestAnimationFrame` de la vue `run`).

## Viewport (résolution virtuelle, `gfx.viewport`)

`gfx.viewport(w, h)` fait dessiner le script dans un champ de `w × h`, que le moteur met à
l'échelle et centre dans la zone, bandes noires à côté. Sans argument, le viewport est abandonné.

Il se glisse en **trois** points, et nulle part ailleurs :
1. le `rlOrtho` de `render_frame` prend les dimensions virtuelles au lieu des logiques — la render
   texture garde la résolution de l'appareil, si bien qu'un sprite agrandi reste net (texture en
   NEAREST) et que le texte reste lisse ;
2. la **composition** vise le rectangle du letterbox au lieu de l'écran entier, avec un
   `ClearBackground` pour peindre les bandes (sans lui, la frame précédente reste visible à côté) ;
3. `gfx_view_map` convertit les coordonnées d'entrée — `mouse_poll`, `mouse.position()` et
   `touch_begin_frame` — pour que le script reçoive des positions dans le repère où il dessine.
   ⚠ **Tout seuil exprimé en pixels d'ÉCRAN garde les coordonnées brutes** : le test de double-clic
   (`mouse_poll`) et la distance minimale du pincement (`Point::raw_x/raw_y`, lu par `pinch_poll`),
   sinon un champ virtuel étroit les divise par le facteur d'échelle — un pixel de garde-fou devenait
   un huitième de pixel réel.
   ⚠ `gfx_view_map` rend un **booléen** « un viewport est actif » : sans viewport les positions
   restent des ENTIERS, comme tous les scripts existants les reçoivent depuis toujours. Une
   conversion neutre doit l'être jusqu'au type — un `Value(double)` inconditionnel changeait
   l'affichage, les clés de map et les égalités entières de tout le dépôt.

`W`/`H`/`CX`/`CY`/`SIZE` valent la taille **virtuelle** (décision de l'utilisateur) : le script n'a
qu'un seul repère à connaître. `window.width`/`height` continuent de rapporter la zone RÉELLE.
`gfx.canvas` abandonne le viewport — il appartient au programme qui l'a demandé — et la
publication des cinq globales passe par un seul endroit, `publish_draw_size`.

**Ce qu'il ne fait pas** : l'interface `ui` est indépendante (cf. plus haut), et la 3D tire son
rapport d'aspect de la fenêtre et non du viewport — c'est une fonctionnalité 2D.

**Densité de la texture de rendu = densité de l'écran, TOUJOURS, dans un rapport constant.**
`s_targetW`/`s_targetH` (la taille réelle de `s_target`, la `RenderTexture` dans laquelle
`draw()` dessine) valent exactement `s_physW`/`s_physH` (la résolution physique du canvas,
`logique × devicePixelRatio`) — jamais un multiple. Seule la taille LOGIQUE (`gfx.canvas(w,
h)`) est un choix du script ; la densité, elle, ne varie jamais.

⚠ **Un plancher de suréchantillonnage fixe (`SSAA = 2`, indépendant de la densité) a été essayé
puis RETIRÉ, diagnostiqué par l'utilisateur.** `s_targetW = max(s_physW, s_logicalW * SSAA)`
gardait ce rapport égal à 1 seulement quand `devicePixelRatio ≥ SSAA` (un iPhone, un Mac Retina) ;
en dessous — la plupart des écrans de bureau, à `devicePixelRatio = 1`, ET la cible **native**
(`s_physW = w`, sans notion de densité) — la texture de rendu restait deux fois plus grande que
ce qui s'affiche, et la composition finale (`DrawTexturePro`, filtrage BILINÉAIRE **sans
mipmap**) devait la réduire de moitié à chaque frame. Cette réduction, sur des traits fins
animés par du bruit (`gfx.strokeSize` sous 1 px, cf. « Polices du moteur » pour le même
repli alpha), scintillait d'une image à l'autre — un artefact de RÉÉCHANTILLONNAGE, pas de
mouvement : sensible à la position sous-pixel du trait, donc visible même sur une animation
lente, et absent sur les appareils où le rapport valait déjà 1. Retirer le plancher (toujours
`s_targetW = s_physW`) généralise à tous les écrans ce que l'iPhone montrait déjà sans lissage
superflu, au prix de bords un peu moins lissés sur un écran à faible densité.

## Compteur mémoire / images par seconde (`gfx.stats`)

Le moteur dessine en bas à droite un relevé qui est **vide tant que tout va bien** : la mémoire **seulement quand elle a
fortement grossi** (plus de la moitié en dix secondes) et le débit d'images **seulement quand il tombe à plus de 5 % sous
la cible** (`draw_fps_overlay`, règles dans `src/frame_rate.h`, testées par `tests/unit/frame_rate_test.cpp`).
**Décision de l'utilisateur** : la cible est le rythme de l'ÉCRAN, pas un 60 fixe. Au navigateur, la boucle attend
l'écran (`requestAnimationFrame`) : le moteur en prend la mesure, `RateWatch`, comme le meilleur débit d'une SECONDE
ENTIÈRE sur les dix dernières secondes, ramené au rythme standard le plus proche (`display_rate_from_best`). ⚠ Une
moyenne lissée image par image (maximum d'un EMA) a été essayée puis RETIRÉE : les à-coups de la boucle du navigateur
la poussaient au-dessus de 63, la cible passait à 75 et un programme à 60 s'affichait lent, mesuré. Rien n'est décidé
avant deux secondes (un chargement n'est pas un programme lent). Natif : la boucle est tenue à 60 par `SetTargetFPS`, la
cible est donc 60, ou le rythme du moniteur s'il est plus bas. **Décision de l'utilisateur pour la mémoire** : elle ne s'affiche que sur une forte augmentation, mesurée une fois par seconde (`MemoryWatch`, même fichier : plus de 1,5 fois la valeur d'il y a dix secondes, pas avant deux secondes de programme, donc ce qu'un programme charge en démarrant ne compte pas), et elle reste affichée **tant qu'elle reste au-dessus de 1,5 fois le niveau d'où elle est partie** : sans ce niveau retenu, la fenêtre glissante la ferait disparaître dix secondes après un saut, alors qu'elle est toujours haute. Une mémoire qui retombe l'éteint. Le relevé n'est
dessiné que quand **deux interrupteurs indépendants** sont allumés : celui du PROGRAMME
(`gfx.stats([enabled])`, sans argument il l'allume, comme `gfx.antialias`) et celui de l'HÔTE
(`Module.setStatsVisible(bool)`, lié dans `wasm_main.cpp`). Deux, parce qu'ils ne se remettent pas à zéro au
même moment : celui du programme revient à « allumé » à chaque démarrage de programme
(`gfx_program_reset`), celui de l'hôte **survit** au démarrage — avec un seul interrupteur, un hôte qui
cache le relevé avant de lancer un exemple le retrouverait allumé. L'hôte joint le module par
`window.__ollinModule`, posé par `app.js` à la résolution du module. Vérifié au navigateur dans les deux
sens, et après un relancement. Non couvert par `tests/run.sh` (`gfx` y est nil).

## Globales moteur (engine-injected globals)

Des globales sont injectées par le moteur, sans déclaration `global` dans le script :

| Nom | Type | Description |
|-----|------|-------------|
| `deltaTime` | FLOAT | Secondes écoulées depuis la frame précédente (`GetFrameTime()`) |
| `elapsedTime` | FLOAT | Secondes écoulées depuis le démarrage du programme (somme des deltaTime) |
| `W` | INTEGER | Largeur de la zone de rendu (défaut : `window.width` selon l'environnement) |
| `H` | INTEGER | Hauteur de la zone de rendu (défaut : `window.height`) |
| `CX` | FLOAT | Centre X de la zone de rendu (`W / 2`) |
| `CY` | FLOAT | Centre Y de la zone de rendu (`H / 2`) |
| `SIZE` | INTEGER | `min(W, H)` — une taille qui tient dans les deux dimensions, pour dessiner un carré sur une zone non carrée |

**Implémentation** :
- `declared_globals_` les contient (pré-ajoutés dans `Compiler::compile()`) → le compilateur accepte ces noms sans `global`.
- `VM::execute()` initialise `deltaTime`/`elapsedTime` à `0.0`, `W`/`H` (int) aux dimensions de `window` (lues via `makeBuiltinModule("window")`), `CX`/`CY` (float) à `W/2`/`H/2` et `SIZE` (int) à `min(W, H)` **avant le top-level** — ainsi `gfx.canvas(W, H)` fonctionne dès le script principal.
- `gfx_canvas()` (graphics_module.cpp) **repositionne** `W`/`H`/`CX`/`CY`/`SIZE` sur les dimensions logiques réelles à chaque `gfx.canvas(w, h)` (via `setGlobal`) → les globales suivent la taille effective du canvas, même si elle diffère du défaut `window`.
- `VM::setGlobal(name, value)` — méthode publique qui trouve l'identifier par nom et met à jour `globals[i]`. Appelée par `callUpdateIfAny()` dans `graphics_module.cpp` avant chaque frame.
- `s_elapsed_time` (statique dans `graphics_module.cpp`) est remis à 0 à chaque `gfx_run()`.
- **Canvas implicite** : `VM::runEntryHooks()` — si un `draw()` existe et que `gfx` est un module (pas le stub), mais que `gfx.canvas()` n'a **pas** été appelé (drapeau `VM::gfxCanvasCreated()`, posé par `gfx_canvas` via `markGfxCanvas()`), le moteur appelle `gfx.canvas(W, H)` → une session graphique démarre sur la seule présence de `draw()`. **Fait APRÈS `setup()`** : `setup()` est un endroit courant pour appeler `canvas()` soi-même ; le créer avant provoquerait un **double `InitWindow`** (crash « memory access out of bounds » en WASM). Le drapeau vit sur le VM (neuf à chaque run playground) → détection fiable même avec le contexte WebGL réutilisé.
  ⚠ **`gfx` n'est un global que si le script le NOMME** (`execute` ne construit que les modules nommés, cf. « Points de passage uniques ») : un `draw()` qui n'écrit jamais `gfx` — un programme qui ne dessine qu'avec `ui`, par exemple — n'avait donc plus de session, le canvas implicite ne démarrait pas, et rien ne l'annonçait. `run_entry_hooks` demande le module lui-même quand le global est absent. Gardé par `tests/gfx_implicit_canvas_test.ol` (sous Xvfb, `tests/run_gfx.sh`).

**Une frame que la boucle n'a PAS exécutée n'est pas du temps passé par le programme**, et cette
interruption est **DÉCLARÉE, jamais devinée** : `gfx_clock_break()` (graphics_internal.h) arme le
moteur, et la première frame de retour compte **zéro** au lieu de l'écart d'horloge. Qui arrête la
boucle le dit — le bouton Pause du playground et de la vue `run` (`mod.clockBreak()` avant
`resumeMainLoop`, capture comprise puisqu'elle relance la boucle le temps d'une frame), les
écouteurs DOM posés une fois par le moteur (`visibilitychange`, `focus`, `blur`, `pageshow`, qui
lèvent un drapeau relu par la frame), et sur desktop la reprise du focus ou la sortie de
minimisation. Mesuré au navigateur : sur 5 s de pause, le plus grand `deltaTime` du programme reste
celui d'avant la pause (0,098 s) — **aucun saut**, contre 5,126 s à l'origine.

⚠ **Plafonner l'écart a été essayé puis RETIRÉ** (`MAX_FRAME_DT = 0,25 s`) : le plafond créditait
encore sa propre valeur à chaque reprise — un quart de seconde d'animation venu de nulle part — et
il punissait une frame simplement lente. Un arrêt connu doit rendre zéro, pas « peu ».

**Ce qui reste NON couvert, faute de signal** : une interruption que personne n'annonce — mise en
veille de la machine, `SIGSTOP`, un débogueur, ou une plateforme dont le déplacement de fenêtre
bloque notre boucle (constaté par la mesure : un gel de 4 s par `SIGSTOP` sous Xvfb rend un
`deltaTime` de 4,009 s). Aucune API ne le rapporte, et un seuil qui le devinerait serait justement
la bidouille écartée ci-dessus.

**`gfx.noLoop()`, `gfx.loop()` et `gfx.redraw()`** (noms de Processing, choisis par l'utilisateur) : le moteur cesse d'appeler `draw()` à chaque image, et RIEN d'autre ne change — `update()`, les entrées, les tweens, la composition, l'interface `ui` et le relevé tournent comme avant, le canvas persistant gardant l'image que `draw()` a laissée. `update()` s'exécutant avant `draw()` dans l'image, un `noLoop()` posé dans `update()` supprime le `draw()` de cette même image ; posé dans `draw()`, il en est le dernier. Un programme démarre avec UN `draw()` dû (`s_redraw_pending`) : un `noLoop()` écrit dans `setup()` peint donc quand même sa première image. Rien ne rappelle `redraw` tout seul APRÈS UN ÉVÉNEMENT (Processing le fait : pas ici, décision de l'utilisateur, « tout le reste doit fonctionner de la même manière »). Seule exception, du MOTEUR : une cible de rendu neuve est noire, donc `create_render_target` doit un `draw()` (`gfx.canvas` rappelé, redimensionnement de la zone), sans quoi un `noLoop` laisse un écran vide ; et sans cible persistante (le repli de `render_frame`, rendu direct) `draw()` est appelé à chaque image, rien ne restant à l'écran. Les deux réglages se remettent à zéro dans `gfx_program_reset`, comme `fitArea`. Gardé par `tests/gfx_loop_test.ol` (Xvfb), dont l'attendu a été vérifié par mutation.

**Règle d'animation** : utiliser `elapsedTime` (ou `deltaTime` accumulé manuellement) plutôt que `time()`. `time()` utilise `Date.now()` dans le navigateur (précision réduite) ; les globales moteur sont basées sur `GetFrameTime()` / `performance.now()`, plus précis et sans artefact.

## Classes natives globales (`native_classes()`, modules.cpp)

Une classe native qu'un script nomme sans la déclarer — `Color`, `Random`, `Tween`, `Osc`, `Request`, `Camera`, `Light`, `Quat` — vit dans **un seul registre**, `native_classes()` : `make_core_module` en pose chaque membre dans `core`, `builtin_func_names()` en tire les noms que le compilateur accepte, et `VM::execute` les installe comme globales. Ajouter une classe, c'est une ligne de ce registre. **Une classe que le build n'a pas** (`Camera`, `Light`, `Quat` sans raylib : `graphics_stub.cpp` rend nil) est NIL, comme `gfx` : le nom est connu et l'erreur est l'appel d'un nil, pas « undefined ».

**Un objet se crée de DEUX façons, qui partagent le même code** : `tween.to(...)` et `Tween(...)`, `sound.osc(...)` et `Osc(...)`, `https.get(...)` et `Request(...)`, `gfx.camera(...)` et `Camera(...)`, `gfx.light(...)` et `Light(...)`. La fabrique du module et l'`init` de la classe appellent la MÊME fonction (`declare_tween_to`, `make_osc`, `start_request`, `camera_fill`, `light_fill`), paramétrée par le nom de l'appelant pour que l'erreur nomme celui que le script a écrit. Pour les poignées à `{slot, gen}` (Tween, Osc, Request), `init` fait adopter à `self` la poignée que la fabrique a construite (`adopt_slot_handle`, module_utils.h). `Quat()` n'a pas d'arguments : l'identité ; les rotations se construisent par les fabriques STATIQUES `Quat.axis(...)` et `Quat.euler(...)` (`static_fn`, sans `self`, comme `Color.gray`) ou par `gfx.quatAxis`/`quatEuler`, qui appellent le même code (`quat_from_axis`, `quat_from_euler`). Une classe de l'utilisateur de même nom masque la native sans conflit.

## Shaders (src/shaders/)

Le GLSL vit dans **`src/shaders/lit.vert` et `lit.frag`**, pas dans du C++. Il est **embarqué** :
`CMakeLists.txt` lit ces fichiers à la CONFIGURATION (`file(READ)` + `configure_file` sur
`src/modules/shader_sources.h.in`) et les colle dans un header généré,
`${CMAKE_BINARY_DIR}/generated/shader_sources.h`, sous forme de chaîne brute. Rien n'est lu sur
le disque à l'exécution — même principe que les polices : le rendu est identique sur toutes les
cibles, WASM comprise, et aucune option de build ne peut le changer.

- **La ligne `#version` n'est PAS dans les `.glsl`** : elle dépend de la cible (`300 es` sous
  emscripten, `330` ailleurs) et `load_lit_shader` la préfixe. C'est le seul morceau de GLSL
  resté en C++.
- **Éditer un `.glsl` suffit** : `CMAKE_CONFIGURE_DEPENDS` relance la configuration
  automatiquement au rebuild, sans appeler `cmake` à la main (vérifié en changeant l'ambiante
  du fragment et en constatant le changement à l'écran après un simple `cmake --build`).
- Les identifiants GLSL (`fragTexCoord`, `instanceTransform`…) sont en camelCase et échappent aux
  conventions C++ : `check_naming.sh` ne parcourt que `src/**/*.cpp` et `src/**/*.h`, donc ni les
  `.glsl` ni le `.h.in`. Le header généré vit dans `build*/`, ignoré par git.
- **Un seul couple de shaders** pour toute la 3D. Il porte cinq sujets — éclairage Blinn-Phong,
  atlas de tuiles, eau animée, test alpha du feuillage, relief tiré de la texture (`gfx.bump`). Le retournement vertical
  (`uFlipV`, cf. « Orientation verticale d'une image ») n'en est pas un cinquième : c'est un uniforme
  et non un attribut d'instance, il ne coûte qu'une soustraction par pixel, et le sens étant une
  propriété de la TEXTURE il n'ajoute rien à la clé de regroupement. Chaque instance
  transporte donc 3 flottants de tuile même quand elle n'en fait rien, et le fragment teste
  `fragTile.x >= 0` à chaque pixel. C'est une **dette assumée** : séparer en variantes ferait
  entrer le programme dans la clé de regroupement des instances (aujourd'hui `(maillage, texture)`),
  donc un tri et des changements d'état en cours de frame. Seuil de bascule : une **sixième**
  fonctionnalité, ou un attribut d'instance supplémentaire.
  Le relief (`gfx.bump(hauteur, grain)`) prend la LUMINANCE du texel comme hauteur et plie la normale par les
  dérivées d'écran de la hauteur et de la position (`bent_normal`) : aucune tangente, aucun attribut, aucune seconde
  texture. Un uniforme `bump` à 0 ne coûte qu'un test, et le chemin d'atlas n'y passe jamais. Le grain (bruit de valeur)
  n'apparaît que là où un texel couvre plus d'un pixel (`fwidth` des texels), si bien qu'une vue lointaine ne change pas.
  Les dérivées sont prises par blocs de 2×2 pixels : un grain plus fin que cela se froisse, d'où des fréquences
  basses (1,5 et 3,5 texels⁻¹) et une amplitude de l'ordre du dix-millième du rayon pour un globe.
  ⚠ **Un terrain déformé ne se fait PAS par des attributs d'instance** : `corners`, `cornerSlopes`,
  `mixCorners` et `blendColor` (hauteurs, normales et couleur par coin d'un cube) ont été ajoutés puis
  RETIRÉS. Ils faisaient porter 16 floats de coin à CHAQUE instance — une voiture comme un cube
  ordinaire — et des branches au vertex shader, pour un terrain dont chaque cellule coûtait 24 sommets
  dont quatre visibles ; `gfx.heightfield` (maillage, cf. plus bas) les remplace sans rien
  ajouter à l'instance. Un futur besoin de relief par instance se discute, il ne se rajoute pas.
  La couleur par sommet ne compte NI pour l'une NI pour l'autre, et c'est vérifiable : elle
  n'ajoute aucune branche (une multiplication de plus dans `fragColor`) et rien à l'instance —
  l'attribut est celui du MAILLAGE, déjà présent dans son VAO. Le seuil est inchangé.

**`fxaa.frag` est un SECOND shader, indépendant du couple `lit.vert`/`lit.frag`** : il ne s'applique
qu'à la composition finale (`DrawTexturePro` de `s_target` vers l'écran, dans `graphics_module.cpp`),
jamais à `draw()` lui-même. Raison d'être, à ne pas confondre avec le plancher de suréchantillonnage
retiré (cf. « Viewport ») — **ce sont deux causes distinctes du même symptôme rapporté (scintillement
du vortex)** : `s_target` n'a AUCUN MSAA (déjà noté par `subpixel_stroke`), donc un trait animé sous
1 px se rastérise à bord dur et SAUTE d'une rangée de pixels à l'autre d'une image à l'autre — un
défaut qui existe même quand la densité de la texture de rendu égale déjà celle de l'écran (donc non
corrigé par le retrait du plancher). `load_fxaa_shader` charge un unique fragment shader (pas de
vertex shader : `LoadShaderFromMemory(nullptr, fs)` réutilise le vertex shader par défaut de raylib,
comme le fait son propre exemple `shaders_postprocessing.c`) ; réinitialisé aux DEUX mêmes points que
`reset3d_graphics_state()` dans `gfx_canvas` (réutilisation du contexte WebGL, recréation native),
bien que son code ne dépende jamais du programme — l'id GL, lui, devient invalide aux deux.

Trois pistes plus lourdes ont été écartées, chacune pour une raison vérifiée dans le code plutôt que
supposée :
- **MSAA manuel** : `LoadRenderTexture` (rtextures.c, raylib 6.0) ne prend aucun paramètre
  d'échantillonnage — une texture multi-échantillonnée ne peut d'ailleurs pas être ÉCHANTILLONNÉE
  directement (il faudrait un second FBO résolu par `rlBlitFramebuffer` avant que quoi que ce soit,
  capture ou composition, ne relise `s_target`). Gardé en réserve si FXAA s'avère insuffisant.
- **`rlEnableSmoothLines()`** (`GL_LINE_SMOOTH`) : absent de GLES/WebGL, donc inopérant sur la cible
  WASM — écarté sans essai.
- **raylib ne fournit PAS de shader FXAA « officiel »** malgré l'exemple `shaders_postprocessing.c` :
  `FX_FXAA` et son libellé y sont COMMENTÉS, sans fichier `.fs` correspondant dans `resources/`. Le
  shader a donc été écrit depuis l'algorithme public (Lottes/NVIDIA), pas copié.

**Vérifié par comparaison A/B, pas par lecture du shader** : même scène, même ligne de balayage,
capturée sous Xvfb avec et sans le shader (binaire reconstruit après `git stash` des seuls fichiers
FXAA). Sans FXAA, un bord de trait est BINAIRE (`0, 0, 77, 0, 0`) ; avec, un vrai dégradé apparaît
(`0, 0, 15, 45, 7, 0` un peu plus loin) — 14 valeurs de gris distinctes sur la ligne contre 2. Compile
et s'exécute sans erreur sur les deux cibles réellement utilisées : GL 3.3 (`build-gfx`, Xvfb) et
GLES3/WebGL2 (WASM, chargé directement via `OllinModule({...})`, en contournant l'éditeur du
playground).

**`gfx.antialias([enabled[, size]])` est une fonction du LANGAGE**, pas un réglage hôte — une
première version passait par une case à cocher du playground/run (bascule JS, liaison WASM
`Module.setFxaaEnabled`) ; retirée à la demande de l'utilisateur au profit d'un appel Ollin, plus
direct et disponible aussi en natif (`build-gfx`), pas seulement au navigateur. `size` règle
`spanMax`, la distance (en texels) sur laquelle le shader peut glisser le long d'une arête
détectée avant de mélanger (`fxaa.frag`) — PAS un nombre d'échantillons ni un rayon de flou dans
toutes les directions : FXAA ne fait jamais plus de 4 lectures de texture pour le mélange, quelle
que soit `size`, donc l'élargir ne coûte rien de plus. `s_fxaa_enabled`/`s_fxaa_span`
(`graphics_module.cpp`) sont un réglage du PROGRAMME EN COURS, comme l'éclairage 3D : remis à
`true`/`8.0` à chaque `gfx.canvas()`, au même endroit que `reset3d_lighting_state()` — un
script n'hérite jamais du réglage du précédent. Indépendant de `s_fxaa_ready` (le chargement du
shader, jamais rechargé pour un simple bascule) et de `with_area` (pur état, aucun appel GL
direct, comme `strokeSize`/`fontSize` — à la différence de `blendMode`, qui appelle
`BeginBlendMode`).
**Vérifié par comparaison A/B, pas seulement par compilation** : sous Xvfb, `size` à sa valeur
par défaut (8) donne un dégradé sur deux pixels aux deux bords d'un trait (`19, 77` et `78, 13`) ;
désactivé (`antialias(false)`), les deux bords sont des pixels isolés (`77` et `131`) ; `size = 1`
retrouve le bord isolé (`77`) sur l'arête la moins inclinée tout en gardant le dégradé sur
l'autre (`78, 13`) — cohérent avec un paramètre qui borne la PORTÉE du lissage, pas son
activation globale. Confirmé sans erreur sur les deux cibles (`build-gfx` sous Xvfb, WASM/WebGL2
via `OllinModule({...})`).

## Modèles 3D des exemples (docs/samples)

Six fichiers, chacun pour une raison distincte, et chacun avec sa licence :

| Fichier | Ce qu'il prouve | Licence |
|---|---|---|
| `rubik.glb` | une texture en ATLAS, chaque face lisant sa cellule | à nous |
| `terrain.glb` | une couleur PAR SOMMET, sans image | à nous |
| `teapot.glb` | une surface PARAMÉTRIQUE, pavée par le script | données de Newell, libres |
| `suzanne.obj` | de la géométrie sculptée, teintée par le `fill` | CC0 (Khronos/UX3D) |
| `dragon.glb` | la masse : 91 216 triangles | crédit obligatoire, **NON commercial** |
| `helmet.glb` | une texture peinte SUR de la géométrie sculptée | CC-BY 4.0 + **CC-BY-NC** 4.0 |

**Plus aucun modèle ne porte une couleur de matériau PAR MAILLAGE** : `armillary.glb` était le
seul, et il a été retiré à la demande de l'utilisateur. Le chemin existe toujours dans
`drawModel` (la couleur diffuse est lue par maillage et multipliée par le `fill`), mais il n'est
plus exercé par aucun exemple — c'est un trou de couverture connu, pas un oubli.

Les trois convertisseurs partagent `tools/gltf_util.py` (lecture d'un `.glb`, d'un accesseur,
rotation, écriture).

**Couleur PAR SOMMET** : `terrain.glb` (engendré par `tools/gen_terrain_glb.py`, modèle à nous,
aucune licence tierce) porte un `COLOR_0` et se colore par l'altitude — un seul maillage, beaucoup
de couleurs, aucune image, un seul appel de dessin. Côté moteur, `lit.vert` déclare `in vec4
vertexColor` : raylib lie ce NOM à l'emplacement d'attribut 3 avant l'édition de liens
(`glBindAttribLocation`, `rlgl.h`), qui est justement celui du VBO de couleurs d'un maillage.
⚠ Un maillage SANS `COLOR_0` laisse cet emplacement sans tampon, et OpenGL sert alors la valeur
générique — `(0, 0, 0, 1)` par défaut, donc un modèle NOIR. `lit_begin_draw` pose donc la constante
blanche une fois par dessin (`rlSetVertexAttributeDefault`), un maillage qui a le tampon
l'emportant depuis son propre VAO ; c'est ce que fait raylib dans son `DrawMesh`. Vérifié : les
rendus de Suzanne et du casque sont identiques à l'octet avant et après le changement.

**Texture en ATLAS** (`rubik.glb`, engendré par `tools/gen_rubik_glb.py`) : les 26 pièces sont de
la vraie géométrie séparée par un jeu, et non une grille peinte sur une boîte — les arêtes se
voient et la lumière les accroche. Les UV d'une face sont calculées DEPUIS la position du sommet
sur cette face, donc le motif s'aligne par construction, sans table à tenir en accord.
Le **cube est MÉLANGÉ PAR DES ROTATIONS LÉGALES** (25 quarts de tour, graine fixe) : l'état est
donc réel et résoluble, et le fichier reproductible. **Aucune table d'adjacence n'a été écrite** —
un sticker est identifié par la POSITION de sa pièce et sa propre NORMALE, et un quart de tour fait
tourner les deux vecteurs, si bien que la géométrie tient la comptabilité. C'est l'idée des UV
ci-dessous, et c'est ce qui rend les tours contrôlables : `check_layout` vérifie que **quatre tours
identiques ramènent le cube à son état de départ**, que les 54 stickers sont bien là et qu'il en
reste neuf de chaque couleur. Vérifié aussi à zéro tour : chaque face ressort unie et de la bonne
couleur, ce qui valide le placement des stickers dans l'atlas. Un cube résolu n'aurait montré qu'une
couleur par face, soit ce que l'atlas est censé dépasser.
Trois points appris à la mesure : la grille doit remplir sa cellule EXACTEMENT (`3 × sticker +
4 × interstice == cellule`, sinon le pixel qui reste élargit la dernière bordure et les stickers
ne sont plus centrés) ; les UV sont **rentrés d'un demi-pixel** dans leur cellule (sans quoi le bord échantillonne la face voisine et une bande de la
mauvaise couleur court le long des arêtes) ; et l'orientation des quads est **vérifiée par le
calcul** (`check_layout`) — mes deux faces latérales étaient enroulées à l'envers, donc éliminées
par le back-face culling, et rien ne le signale : le cube sortait simplement ouvert sur deux côtés,
ce qu'un rendu seul a révélé.

**Surface PARAMÉTRIQUE** : `teapot.glb` est la théière de Newell (Utah, 1975) — 32 patchs de
Bézier sur 290 points de contrôle — pavée par `tools/gen_teapot_glb.py`, qui porte le jeu de
données en littéral. Trois conséquences : le modèle se reconstruit à n'importe quelle finesse, il
ne dépend d'AUCUN hôte (les sites qui publient les `.bpt` sont refusés par le proxy), et les
normales viennent des dérivées de la surface. Les données ont été analysées, pas retapées, et
vérifiées à la lecture (32 patchs, 290 points, indice maximal 289).
⚠ Plusieurs patchs **dégénèrent** (une rangée entière repliée sur un seul point : pointe du
couvercle, extrémités du bec) — une tangente y est nulle, donc le produit vectoriel aussi.
`patch_normal` échantillonne alors légèrement en retrait au lieu de rendre un vecteur nul.

**Un maillage raylib ne peut pas dépasser 65 535 sommets** : `Mesh` range ses indices en
*unsigned short*, et le chargeur CONVERTIT un tampon d'indices 32 bits en 16 bits avec un simple
avertissement. Le dragon (76 809 sommets d'un seul tenant) sortait donc en gerbe de triangles
pointant n'importe où — constaté à l'écran, pas déduit. `tools/convert_dragon_glb.py` le découpe
en primitives de 65 535 sommets au plus (deux ici, donc deux maillages et un appel de dessin de
plus), ce qui est la seule correction possible côté données. Toute géométrie importée plus grosse
que cela rencontrera la même limite.

**Un modèle emprunté ne s'ajoute qu'avec sa provenance vérifiée et un script qui la rejoue.**
`suzanne.obj` vient de `KhronosGroup/glTF-Sample-Assets`, © 2017 UX3D, par Norbert Nopper, sous
**CC0 1.0 Universal** — domaine public, et le crédit est gardé quand même dans l'en-tête du
`.obj`. La licence a été LUE avant de prendre le fichier, et
`tools/convert_suzanne_obj.py` retélécharge la source et refait la conversion : c'est lui qui rend
la provenance contrôlable au lieu d'un binaire mystérieux.

`dragon.glb` est le dragon scanné par le **Stanford Computer Graphics Laboratory**, repris de la
décimation de `KhronosGroup/glTF-Sample-Assets` (`DragonAttenuation`) par
`tools/convert_dragon_glb.py`. Sa licence **n'est pas CC0** : elle exige le crédit, autorise la
redistribution gratuite mais **interdit l'usage commercial sans autorisation** — restriction
portée par ce seul fichier, à connaître avant d'en faire quoi que ce soit d'autre. Le crédit vit
dans `asset.copyright` du glTF. Seul le maillage du dragon est repris, la rotation du nœud est
cuite dans les sommets ET les normales, et aucun matériau n'est écrit — le `fill` décide de la
couleur.

`helmet.glb` est le **Damaged Helmet**, le modèle que tous les moteurs de rendu PBR montrent
depuis 2016, repris de `KhronosGroup/glTF-Sample-Assets` par `tools/convert_helmet_glb.py`. Sa
licence est **double** : © 2018 ctxwing pour la reconstruction et la conversion glTF (CC-BY 4.0),
© 2016 theblueturtle_ pour la version antérieure du modèle (**CC-BY-NC** 4.0) — crédit obligatoire
et pas d'usage commercial, comme le dragon. Les deux crédits vivent dans `asset.copyright`. Seules
la géométrie et la texture de couleur de base sont reprises : la source porte aussi des cartes
métallique-rugosité, émissive, d'occlusion et de normales que notre shader n'échantillonne jamais,
soit 2,7 Mo que le moteur ne peut pas lire (1,5 Mo livré contre 3,8 Mo à la source).

## Affichage 3D + éclairage (graphics_module.cpp)

La 3D s'appuie sur raylib (`Camera3D`, `BeginMode3D`/`EndMode3D`, `GenMesh*`) mais les **solides pleins** passent par un **batcher retained à instancing** avec un shader Blinn-Phong custom. Fonctionne desktop (GL 3.3) **et** WebGL2/GLES3 (vérifié).

- **Intégration frame** : `gfx.begin3d(cam)` → `BeginMode3D` (perspective + depth test) et réinitialise les buckets ; `gfx.end3d()` flushe les buckets puis `EndMode3D` (restaure l'ortho 2D → HUD 2D possible ensuite). Bloc ouvert **dans** `draw()`, donc dans la `RenderTexture` `s_target`.
- **Batcher instancié** : `cube/sphere/cylinder/plane` en `fill` n'affichent rien — ils **empilent** une instance `{transfo = local·pileMatrices, tint = couleur fill}` dans un bucket `(shape, texture)` (`s_buckets`), où `local = scale·translate` (placement) et `pileMatrices = rlGetMatrixTransform()` capturée à l'appel. `end3d`/`flush3dBuckets` résout chaque bucket en **UN** `DrawMeshInstanced` custom (réplique de raylib + **2ᵉ VBO d'instance couleur** → couleur PAR INSTANCE) avec des VBO d'instance **persistants** (create/grow + `glBufferSubData`, pas de churn). Meshes unitaires en cache (`GenMeshCube/Sphere/Cylinder/Plane`) ; draw indexé ou non selon `mesh.indices`. Le **fil de fer** (`stroke`), `grid`, `line3d`, `point3d` restent en **immédiat non éclairé** (dessinés pendant la collecte ; `flush3dBuckets` fait `rlDrawRenderBatchActive` avant les draws instanciés).
- **Transformations 3D** : `translate(x,y[,z])`, `rotate(deg[,ax,ay,az])`, `rotateX/Y/Z(deg)`, `scale(s|sx,sy|sx,sy,sz)` pilotent la pile rlgl. `begin3d` fait un `rlPushMatrix` (refermé par `end3d`) → tout le bloc est en mode « transform » : translate/rotate/scale écrivent dans `RLGL.State.transform` (espace monde, lu par `rlGetMatrixTransform()`) **qu'ils soient encadrés par `push`/`pop` ou « nus »** (cumulatifs). Chaque instance fige cette transfo (`pushInstance`), et les primitives immédiates l'appliquent (`transformRequired`) → même sémantique pour tous. Le MVP du flush utilise `s_view3d` (vue figée au `begin3d`), la modelview restant = vue.
- **Shader** (`loadLitShader`, embarqué en littéral, `#version 330` desktop / `300 es` WASM via `#ifdef __EMSCRIPTEN__`) : `instanceTransform` (auto) + `instanceColor` (attribut custom via `GetShaderLocationAttrib`) + `texture0`. `final = texture(uv) × tint`, puis Blinn-Phong (ambient + 1 lumière) ; le reflet est un réglage du frame, `gfx.specular(force, exposant)` (0,3 et 16 par défaut, remis à zéro à chaque `canvas`), qui vaut pour toute surface éclairée : le shader ne distingue pas une mer d'une terre, un script qui veut un reflet seulement sur l'eau le coupe et le dessine lui-même. **Opt-in** : sans lumière (`s_lighting_used=false`), ambient forcé à blanc + lumière off ⇒ rendu plat (aucune régression).
- **Une direction nulle est REFUSÉE** pour une lumière directionnelle (`apply_light_from_instance`,
  donc à la création comme au `setDir`) : le shader calculerait `normalize(vec3(0))`, indéfini —
  mesuré comme « la lumière ne contribue rien » sur llvmpipe, mais rien ne le garantit ailleurs. Une
  lumière ponctuelle n'a pas ce cas, sa position étant un lieu et non une direction. Non figeable
  dans `test_errors.sh` (`gfx` y est nil) : vérifié sous Xvfb.
- **Éclairage** (phase 1 : ambient + 1 lumière) : `gfx.ambient(v|couleur)` ; `gfx.light("dir"|"point", x,y,z [,couleur])` renvoie un objet **classe `Light`** (patron `makeClass`) — méthodes `setDir`/`setPos`/`setColor`/`enable` qui mutent l'état global via `applyLightFromInstance`. Réinitialisé à chaque `gfx_run` (`reset3dLightingState`, statiques persistants en WASM).
- **Textures** : toute image chargée ou créée est échantillonnée en **NEAREST** (le défaut de rlgl, ni lissage ni mipmaps) : étirée, elle montre des carrés, et réduite elle scintille. `image.filter(img, "linear"|"mipmap")` change cela ; c'est un réglage de la TEXTURE, pas de la frame. `gfx.texture(img)` lit l'id GL via `image_gl_texid(handle.id)` (accessor ajouté à image_module) ; `noTexture()` → texture blanche 1×1 (`whiteTexId`). `s_cur_tex3d` se comporte comme `fill`/`stroke` : remis à 0 dans `resetStyles` chaque frame.
- **Atlas de tuiles (terrain voxel)** : `gfx.tileset(img, cols, rows)` déclare un atlas (grille de tuiles, filtrage NEAREST) ; `gfx.tiles(top, side, bottom)` / `gfx.tile(t)` fixent les tuiles du prochain cube (état, comme `fill` ; -1 = aucune). Un **3ᵉ attribut d'instance** `instanceTile` (vec3, VBO `vboT` pour les chunks / `s_inst_vbo_tile` pour l'immédiat) porte le triplet ; le shader **choisit la tuile selon la normale** (dessus/côté/dessous) et échantillonne l'atlas (`(cell + fract(uv)) / atlasGrid`, inset anti-bleeding). `tile.x < 0` → chemin classique (texture0 @ fragTexCoord, modèles/immédiat). **1 seul draw call par chunk conservé** — l'atlas est lié par `drawChunk` (à la place du blanc). L'atlas est généré en Ollin via le module `image` (`create`/`setPixel`/`endPixels` — render texture, échantillonnée SANS flip V car mise à jour par `UpdateTexture`, pas par rendu).
- **Test alpha sur le chemin d'atlas** (`if (texel.a < 0.5) discard;`) : un trou de la TUILE perce le cube, ce qui permet un feuillage ajouré sans retirer un seul cube (`voxel_world.ol`, paramètre `trous` de `putTile`). Franc et non fondu, donc **indépendant de l'ordre de dessin** : les cubes restent dans le groupe opaque, rien à trier. Limité au chemin d'atlas (`fragTile.x >= 0`) — une texture semi-transparente posée sur un modèle garde son fondu, et l'eau n'est pas concernée (sa transparence vient de la couleur d'instance, pas de la texture).
- **Terrain en maillage (`gfx.heightfield({cols, rows, x, z, cell, heights, …})`)** : un cube par cellule coûte 24 sommets pour un dessus de 4 (83 % de gaspillage, et des points noirs aux jointures). `heightfield` construit UN `Mesh` raylib (`UploadMesh`, indices 16 bits donc **65 535 sommets au plus** par morceau) aux positions MONDE, et le range comme un groupe d'une instance à l'identité : la valeur rendue est un handle de chunk ordinaire (`drawChunk`, `freeChunk`, `inFrustum` marchent), qui porte en plus sa sphère englobante `x, y, z, r`. `InstGroup::owns_mesh` fait décharger le maillage avec le groupe (les cubes unité, eux, sont partagés et jamais déchargés). **`gfx.terrainHeight(x, z)` relit la hauteur sur les triangles MÊMES du maillage** (diagonale du coin (-x,-z) au coin (+x,+z)), en parcourant les morceaux vivants — chaque groupe garde donc une copie de ses hauteurs (`hf_*` de `InstGroup`, vidée à la libération). Un script qui pose un objet sur le sol l'appelle au lieu de refaire la triangulation : tant qu'il la reproduisait, changer la diagonale l'aurait fait flotter ou s'enfoncer sans erreur, et rien ne le testait (`gfx` est nil dans la suite). La couleur vient du `vertexColor` du maillage (le `fill` n'y compte pas) et les normales de `slopesX`/`slopesZ` fournis, pour qu'un bord partagé entre deux morceaux soit éclairé comme une seule surface ; sans eux, différences centrées, continues à l'intérieur d'un morceau seulement.
- ⚠ **Remplacer `transpose(inverse(mat3(m)))` du vertex shader par la matrice des cofacteurs a été ESSAYÉ puis RETIRÉ, mesure à l'appui.** La matrice des cofacteurs (`cross` des colonnes, signe du déterminant rétabli) donne la même direction de normale, et les rendus sont identiques à l'octet — y compris sous une rotation, une échelle non uniforme et une échelle miroir. Mais sur 400 images d'une scène de terrain en rendu logiciel (llvmpipe) : 7,51 s avec les cofacteurs contre 7,40 s avec l'inverse, donc aucun gain. Une fois le terrain en maillage (≈ 3 000 sommets à l'image au lieu de 181 700), le vertex shader n'est plus le goulot ; ne pas refaire sans une scène qui en redevienne un.
- **Tuile animée** : `gfx.tileAnim(t)` désigne une tuile dont l'UV défile (`uniform uTime` = `GetTime()`, `uniform animTile`) → eau qui ondule sans recuire les chunks.
- **Transparence (eau)** : à l'enregistrement, `endChunk` **scinde** les instances en 2 groupes selon l'alpha de la couleur d'instance (`col.a < 250` → groupe transparent) et renvoie `{id, idw, count, wcount}`. Chaque groupe garde son **propre mesh** (`s_rec_mesh` opaque = cube, `s_rec_mesh_w` transparent = **plane** pour l'eau) → l'eau est une **surface plane** au niveau de la mer (`gfx.plane`, une par colonne, jointives = surface continue), PAS une pile de cubes (sinon on verrait les faces internes). `drawChunk` dessine l'opaque (`id`) ; `gfx.drawChunkAlpha(handle)` dessine le transparent (`idw`) en `BLEND_ALPHA` (depth test+write gardés → occlusion propre). **Ordre obligatoire** côté script : TOUT l'opaque (boucle `drawChunk`) PUIS TOUTE l'eau (boucle `drawChunkAlpha`) dans le même `begin3d`. `freeChunk` libère les deux groupes. Les slots de `s_groups` libérés sont **recyclés** via `s_free_groups` (`placeGroup`) → `s_groups` reste borné en streaming infini ; un chunk sans eau ne crée **pas** de groupe transparent (`idw = 0`). `freeGroupById` ne rend un slot au pool que s'il était vivant (double-libération idempotente).
- **Caméra** : classe native `Camera` ; `gfx.camera(...)` renvoie une INSTANCE (`px,py,pz, tx,ty,tz, fovy`). Méthodes : `setPos`, `lookAt`, `move`, `orbit(angle rad, rayon [, hauteur])`. `cameraFromMap()` la relit (up +Y, perspective) ; `s_cam3d` fournit `viewPos` au shader.
- **Profondeur** : la RT raylib porte un depth buffer (desktop + GLES) ; `gfx.clear(couleur opaque)` efface couleur **+ depth** (`rlClearScreenBuffers`).
- **Garde-fou** : `s_in_3d` ; `runUserCallbacks` appelle `end3dInternal()` si `draw()` oublie `end3d` (flush + rééquilibre la pile). `end3d` idempotent.
- **Quaternions** (`graphics_quat.cpp`, math raymath pure, fichier séparé) : classe native `Quat` ; fabriques `gfx.quat()`/`quatAxis(ax,ay,az,deg)`/`quatEuler(pitch,yaw,roll)` (**degrés**) ; méthodes `mul`/`slerp`/`normalize`/`inverse`/`rotateVec` (renvoient de NOUVELLES instances, valeurs immuables). `gfx.rotateQuat(q)` (dans graphics3d.cpp) applique `QuaternionToMatrix(q)` via `rlMultMatrixf` (gauche-multiplie comme `rlRotatef` → compose comme `rotate`). `quatFromInstance()`/`makeQuatInstance()` = pont graphics3d↔graphics_quat.
- **Perf/limites** : 1 draw call par `(shape, texture)` — le nombre de **couleurs** n'ajoute pas de draw call (couleur par instance). `cylinder` est **mono-rayon** (`x,y,z,r,h`) : contrainte du mesh unitaire figé. Models externes = extension additive (bucket déjà keyé `(mesh, texture)`).


## Ce qu'un nœud d'AST répond pour lui-même

Trois questions vivent **sur le nœud**, dans `ast.h`, au lieu d'une cascade de `dynamic_cast`
tenue à la main ailleurs — les deux premières sont documentées plus haut, la troisième les
complète :

| Question | Méthode | Défaut |
|---|---|---|
| quels noms je déclare au niveau module | `Stmt::exported_names` | vide |
| quels sous-corps je porte | `Stmt::for_each_body` | aucun |
| quelles expressions je porte moi-même | `Stmt::for_each_expr` | **purement virtuelle** |
| quelles sous-expressions je porte | `Expr::for_each_child` | **purement virtuelle** |

`for_each_expr` remplace **onze** méthodes `visit` de `HasFuncQuery` et la cascade de
`loop_body_alias_safe`, qui énuméraient à la main `s.value`, `s.values`, `s.key`, `s.targets`…
Comme `for_each_child`, elle est **purement virtuelle** : un nœud qui oublierait de répondre
rendrait « aucune expression », donc « aucune fonction ici », et le compilateur recyclerait un
registre encore tenu par une upvalue ouverte — exactement la classe de bug corrigée quatre fois
dans ce dépôt. `HasFuncQuery` ne garde que quatre `visit`, dont le conservatisme mesuré de
`switch` et `enum` ; `loop_body_alias_safe` garde sa liste des sortes AUTORISÉES, qui est un
garde-fou voulu et non une énumération de champs.

## Résolution d'un `import` (le chemin résolu = IDENTITÉ du module)

Un chemin d'`import` est résolu **relativement au dossier du fichier importateur** (`base_dir_ +
path`, sauf chemin absolu), puis **normalisé** — `.` et `..` réduits (`path_normalise`, parser.cpp).
Le chemin résolu est l'**identité** du module : clé du registre de sources, clé de déduplication des
imports, et nom sous lequel un projet web forké range le fichier. Sans normalisation,
`model_3d/../lib/trackball.ol` et `lib/trackball.ol` étaient deux modules distincts — la bibliothèque
partagée par trois exemples aurait été analysée sous trois noms, et un projet forké aurait porté un
fichier dont le chemin remonte l'arborescence.

- **Le fichier d'entrée n'est PAS une exception** : `wasm_main.cpp` dérive `base_dir` du nom du
  fichier exécuté, comme `main.cpp` l'a toujours fait. Il passait `""` en dur, si bien qu'un exemple
  rangé dans un sous-dossier cherchait ses voisins à la racine — il tournait en natif et pas sur le
  web, et le 404 du préchargement était silencieux (constaté au navigateur).
- **La même règle vit en DEUX endroits** qui doivent rendre la même chaîne : `src/paths.h` (le
  moteur), et dans `docs/lib/pg-run.js` le préchargement des imports d'un exemple
  (`preloadSampleImports`, qui part du dossier du fichier d'entrée) et le ramassage d'un fork
  (`collectSampleProject`). Les deux fonctions JS partagent `resolveImport`/`pathNormalise`.
- `tests/check_samples.sh` parcourt `docs/samples/**` et identifie un fichier par son **chemin
  relatif** ; il DÉDUIT les bibliothèques au lieu de les lister — un `.ol` importé par un autre en
  est une — et signale aussi un `import` visant un fichier disparu.
- **Les rappels d'entrée par CONVENTION dans le fichier d'entrée**, pas par contrainte. Un
  fichier importé PEUT les déclarer, et ils s'exécutent — vérifié dans les deux sens : un `draw()`
  d'un module tourne (avec `as` comme sans), et un `func keyboard.pressed` d'un module pose bien
  le champ. Rien ne regarde qui a écrit : `keyboard_poll` lit `kbd.map_get("pressed")`, un champ
  de la map du module PARTAGÉE, et `setup`/`update`/`draw` sont cherchés par `get_global` — un
  `import` étant aplati dans le programme, une fonction du premier niveau d'un module est une
  fonction du programme. La raison de les garder groupés est qu'une seconde déclaration du même
  rappel **écrase** la première en silence, le dernier import gagnant : on veut un seul endroit qui
  dise quelle touche fait quoi.
  ⚠ **Ce qui ne peut PAS recevoir un rappel, c'est une CLASSE** — aucun mécanisme n'abonne un objet
  au moteur. D'où les relais d'une ligne en tête de `joystick.ol` et de `trackball.ol`, qui
  resteraient nécessaires même écrits dans un module. En revanche un `global` déclaré dans un module est
  partagé, et une fonction de l'hôte peut lire un `const` du module (et l'inverse) : c'est ce qui
  permet de sortir les données et leurs constructeurs. ⚠ Un `const` de l'HÔTE, lui, est une locale
  du corps principal : un module ne le voit pas (`UFO_HUM` a dû suivre les sons dans `sounds.ol`).

## Chemins : `src/paths.h`, le seul endroit qui décide de ce qu'un chemin veut dire

`path_dir`, `path_normalise`, `path_is_absolute`, `path_resolve`, `program_dir` et
`asset_candidates` vivent **dans une seule unité**. Les mêmes règles servent à trois familles
d'appelants — l'instruction `import` (l'identité d'un module), les deux points d'entrée (le dossier
du programme) et les chargeurs de ressources —, et chacune ayant écrit sa version, elles ont
divergé : une entrée en sous-dossier cherchait ses voisins à la racine, et un chemin de ressource
n'était jamais normalisé alors qu'un import l'était toujours.

**Une ressource se cherche À CÔTÉ du programme.** `gfx.model("rubik.glb")` et
`image.load("logo.png")` désignent un fichier par un nom NU ; `asset_candidates(nom)` rend la liste
ordonnée des endroits où regarder — le dossier du programme, puis le nom tel quel —, si bien qu'un
chargeur n'a plus qu'une question à trancher : « est-ce que ça a chargé ? ». Un nom **ancré**
(`/…` ou `C:…`) ne rend qu'un candidat, lui-même. `program_dir()` est posé une fois au démarrage par
`main.cpp` et `wasm_main.cpp`, depuis `path_dir`, comme `base_dir`.

⚠ Côté natif, l'existence est **sondée** (`FileExists`) avant de charger : un `LoadModel` qui échoue
alloue quand même un matériau par défaut à défaire, et écrit un avertissement.

- **Ce que cela règle** : un exemple rangé dans son propre dossier y garde ses données, et il ne
  dépend plus du répertoire COURANT du processus — `LoadModel`/`LoadTexture` résolvent depuis le
  CWD, si bien que `model_3d` ne tournait en natif que lancé depuis `docs/samples/`.
- **Le nom écrit dans le code reste la clé** : le préchargeur web (`fetchAsset`, lib/pg-run.js) cherche
  `<dossier de l'entrée>/<nom>` puis `<nom>`, mais déclare toujours l'octet sous le **nom nu**, que
  `gfx.model` et `image.load` interrogent. Un projet forké range donc ses ressources sous ce
  même nom.
- Les six générateurs et convertisseurs de `tools/` écrivent dans `docs/samples/model_3d/`, par
  `sample_path(nom)` (tools/sample_paths.py, que `gltf_util` réexporte en `gl.sample_path`) : le chemin de sortie était recopié six fois, et le
  déplacement des modèles a coûté six retouches identiques.

## Noms exportés par un module (`Stmt::exported_names`)

`import "m" as m` construit `m = {}` puis une entrée par nom déclaré au premier
niveau du module (parser.cpp, `import_stmt`). La liste vient de `collect_top_level_names`,
qui **ne connaît aucune sorte d'instruction** : chaque nœud répond pour lui-même via
`Stmt::exported_names` (ast.h), vide par défaut, redéfini par `VarDeclStmt`,
`FuncDeclStmt`, `ClassDeclStmt` et `EnumDeclStmt` (rien pour `enum a.b`).

**Pourquoi la réponse vit dans le nœud** : la fonction du parser était une cascade de
`dynamic_cast`, donc une nouvelle sorte d'instruction y était ignorée SANS erreur ni
avertissement — `enum` a été livré ainsi, et un module n'exportait pas ses énumérations.
La question est désormais posée à côté de la déclaration du nœud, dans le seul fichier
qu'on édite forcément pour en ajouter une.

**Limite assumée** : le défaut vide n'oblige à rien (une méthode virtuelle pure le
ferait, au prix d'une ligne obligatoire sur les 20 nœuds d'`ast.h`). C'est la proximité
qui protège, pas le compilateur.

## Topologie de l'arbre (`Stmt::for_each_body`)

Même principe pour la DESCENTE : chaque nœud composite déclare ses sous-corps
(`for_each_body`, ast.h) — 9 nœuds, 13 listes d'instructions (un `if` en a trois).
Un parcours combine les deux mécanismes : `accept`/`visit` pour agir SELON la sorte
d'instruction, `for_each_body` pour DESCENDRE.

**Les EXPRESSIONS ont le même mécanisme** (`Expr::for_each_child`, ast.h) : chaque nœud
déclare ses sous-expressions, et `expr_has_lambda` (compiler.cpp) ne pose plus qu'une
question — « suis-je une `FuncExpr` ? sinon je descends ». C'était une cascade de 58 lignes
de `dynamic_cast` énumérant les sortes d'expressions à la main, dont le cas final répondait
« oui » par prudence : `InterpExpr` y manquait, si bien qu'un `"tour {i}"` dans un corps de
boucle interdisait l'aliasage de la variable et le recyclage des registres, sans rien
contenir. ⚠ Contrairement à `for_each_body`, elle est **purement virtuelle** : un défaut
« aucun enfant » ferait taire un parcours au lieu de le rendre prudent — la recherche d'une
lambda ne la trouverait plus. Une feuille répond donc par un corps vide, ce qui est une
ligne et énonce le fait. Le corps d'une `FuncExpr` n'est pas un enfant (ce sont des
instructions) : seules ses valeurs par défaut le sont.

Deux visiteurs l'utilisent, `CollectGlobalsVisitor` et `HasFuncQuery` :
- `HasFuncQuery` : `stmt_any` (la descente unique, aussi employée par `body_has_loop`) demande d'abord au nœud s'il PORTE une fonction
  (déclaration, ou lambda dans une de ses propres expressions), puis descend via
  `for_each_body`. Sa descente était tenue à la main et `do … end` y manquait : le
  compilateur croyait qu'aucune closure ne capturait la variable de boucle, recyclait
  les registres, et la closure lisait un registre réutilisé (valeur d'un autre type).
  **Conservatisme inchangé** : `SwitchStmt`, `ClassDeclStmt` et `EnumDeclStmt`
  répondent « oui » sans regarder, ce qui court-circuite la descente — la conversion
  n'autorise donc AUCUNE optimisation nouvelle. Pour `ClassDeclStmt` c'est même la
  réponse EXACTE : une méthode est une fonction et capture par upvalue (vérifié).
  **Affiner `Switch`/`Enum` a été essayé puis abandonné, mesure à l'appui** : le gain est
  nul, car l'aliasage de la variable de boucle est refusé par `loop_body_alias_safe` dès
  qu'une structure est imbriquée, et `body_has_func` ne pilote que `reg_top_` (registres
  réservés), pas la vitesse. Boucle 10M contenant un switch : +0,9 %, sous le bruit de
  disposition du code (±7 %).

**Non converti, volontairement** : `CollectLocalsVisitor`. Il repose sur le fait de NE
PAS descendre (portée lexicale : les locales d'un bloc sont collectées à part, avec leurs
propres registres). Le convertir toucherait l'allocation de registres pour un gain nul.
C'est le SEUL consommateur de l'AST qui garde une liste de sortes d'instructions écrite
à la main, et un oubli y est sans effet : ne pas descendre est justement son but.

**Question distincte, qui n'a PAS migré dans `ast.h`** : le CRITÈRE de noms de
`CollectLocalsVisitor` / `CollectGlobalsVisitor` (`is_global` ou non, classes comprises
ou non). Il dépend du contexte de compilation, donc seule la question « quels noms au
niveau module » vit sur le nœud (`exported_names`) — ne pas confondre les deux en
voulant « généraliser ».

**Filet de sécurité** : `tests/regressions/language/scopes.ol` déclare un `global` au fond de CHAQUE
sorte de construction et le lit depuis une fonction déclarée AVANT — une descente
manquante fait échouer la compilation sur « undeclared variable ». Les 13 listes ont
été cassées une par une pour vérifier que le test les détecte toutes. Un second jeu de
cas pousse une closure sur la variable de boucle depuis un `do`/`if`/`switch`/`try`
imbriqué : une descente manquante y produirait une valeur corrompue.

## Déclaration de variables (implémentation de l'enforcement)

> Règle de langage (`var` = locale, `global` = globale, obligation de déclaration) : voir `grammar.ebnf` (`varDecl`, `globalDecl`, `assignStmt`).

- Message d'erreur émis : `undeclared variable '<nom>' (use 'var' or 'global')`.
- `declared_globals_` (set) contient : noms de classes, tous les noms déclarés par `global`, les modules et builtins, et les **globales moteur** (`deltaTime`, `elapsedTime`).
- **Pré-scan** : `collectGlobals()` parcourt tout le programme (y compris l'intérieur des fonctions, classes, blocs) et remplit `declared_globals_` **avant** la compilation → les références en avant à un global fonctionnent.
- `VarDeclStmt.is_global` : `collectLocals()` ignore ces déclarations (pas de registre) ; `visit(VarDeclStmt)` émet `STORE_GLOBAL` pour l'init.
- Résolution d'un nom : local (`local_regs_`) → fonction (`func_table`) → upvalue (`resolveUpvalue`) → global (`declared_globals_` → `LOAD_GLOBAL`/`STORE_GLOBAL`) → sinon erreur. Une locale masque donc un global de même nom.
- Garde-fous + branche global dans le compilateur : `visit(AssignStmt)`, `visit(VarExpr)`, `visit(IndexAssignStmt)`.

## Pile de fonctions du compilateur (`fn_stack_`)

Le compilateur tient une pile des fonctions en cours de compilation : la PREMIÈRE entrée est le
corps principal, la DERNIÈRE la fonction que l'on compile. Une entrée porte tout ce qu'une
fonction possède le temps de son corps (tables de portée, index d'upvalues, proto, plancher de
`try`, boucles ouvertes, drapeau de constructeur) ; seuls les compteurs de registres restent
membres, parce qu'ils sont sur le chemin le plus chaud.

La fonction courante était auparavant tenue à part et les englobantes dans une seconde pile. Ce
dédoublement est ce qui avait permis qu'une table soit COPIÉE là où il fallait un lien — une même
variable capturée deux fois consommait alors deux upvalues sur celles que le champ peut nommer
(255 à l'époque, cf. `k_max_upval`).

⚠ **`fn_stack_` est un `std::deque`, jamais un `std::vector`** : le garde de portée de chaque
bloc tient une RÉFÉRENCE sur les tables de sa fonction, et ouvrir une fonction imbriquée empile
une entrée — un vecteur se réalloue et la référence pend (constaté : plantage immédiat sur une
lambda déclarée dans une boucle).

## Tables de portée du compilateur (`src/scope_tables.h`)

Les quatre tables de noms — locales, locales différées, constantes, alias d'import — vivent
derrière **une seule interface, avec DEUX implémentations** (chaînée par défaut, plate en repli)
que rien au-dessus ne distingue : le langage se comporte à l'identique, seul le coût de la
compilation change. On bascule par `cmake -DOLLIN_SCOPED_TABLES=OFF`. **Les chiffres qui
justifient le défaut vivent en tête de `scope_tables.h`**, à côté du code qu'ils décrivent — ne
pas les recopier ici, deux textes finissent toujours par diverger.

⚠ **Une comparaison de deux builds n'a de sens qu'à `CMAKE_BUILD_TYPE` égal** : un relevé donnait
la forme plate 3 à 5 fois plus chère, parce que ce build-là n'était pas en `Release`.

⚠ **Compilation seule et total ne répondent pas à la même question** : sur l'ancien fichier unique `regressions.ol` (aujourd'hui le dossier `tests/regressions/`) la
compilation ne pèse que 25 M d'instructions sur 99 M, si bien que le même écart se lit +19,3 %
sur l'une et +5,0 % sur l'autre. Dire lequel on cite.

**Toutes les tables de noms du compilateur sont en `robin_hood`**, comme le `StringTable` et le
type map du langage. Les alias sont `NameMap<V>` et `NameSet`. ⚠ `NameMap` est la variante
**node** : une recherche rend un POINTEUR sur la valeur, qui doit survivre au travail qui suit.
Les ITÉRATEURS, eux, ne survivent à aucun agrandissement — celui qui en garde un à travers un
appel doit copier la valeur (cf. `visit(CallExpr)`). **Mesuré : le passage à `robin_hood` est
NEUTRE** (entre −0,10 % et +0,33 %) ; il se justifie par la cohérence, pas par la vitesse.

⚠ Une variable de boucle est liée dans la portée COURANTE, la boucle n'ayant pas de portée à
elle : `innermost()` est là pour ça, et la remise en place doit viser cette table-là — chercher
dans toute la chaîne trouverait un homonyme hérité et le recopierait dans la portée interne.

## Allocateur de registres (Compiler)

- Les paramètres de fonction occupent R[0..n_fixed-1]
- Les variables locales (pré-scannées via collectLocals) occupent R[n_fixed..locals_top-1]
- Les temporaires sont alloués au-dessus de locals_top_ et libérés après chaque statement
- `local_regs_` mappe nom → index de registre (valable dans une portée de fonction)
- `reg_count_` = max registres utilisés → stocké dans `FuncProto.reg_count`
- À l'appel de fonction, la VM resize regs[] pour loger le nouveau frame

**`reg_count_` est le point haut de `reg_top_`, et il ne se maintient QU'EN un endroit** :
`bump_reg_count`, `reserve_regs_to`, `alloc_reg`, `alloc_regs` (compiler.h). C'est ce compte
que `FuncProto.reg_count` publie, et donc ce qui borne les slots de résultat d'un builtin
(cf. « Invariant registre ») : il était réaffirmé par une cinquantaine de copies du même `if`,
et un seul oubli sous-évalue le compte et laisse un builtin écrire hors de son frame.

**`compile_into(e, dest, dest_at_top)` — écrire DANS la case plutôt que copier ensuite.**
`dest_at_top` dit que `dest` est le sommet de la zone de travail : les emplacements d'arguments
d'un appel et les valeurs d'un `return`. Le drapeau autorise deux choses qui s'excluaient :
réserver `dest + 1` pour que l'opération finale s'écrive directement dans `dest`
(`f(n - 1)` coûte un `SUB` au lieu d'un `SUB` plus un `MOVE`), et laisser un nœud qui alloue son
propre registre — un appel, une map — **tomber** sur `dest` sans `MOVE`. C'est le seul chemin de
`compile_consecutive`, donc de tous les arguments et de tous les retours : **−11,8 % sur `fib`**,
mesuré. `RETURN A, 1` recopiant `R[A]` dans `R[0]`, une valeur de retour unique n'a besoin
d'aucun registre particulier : le `MOVE` qui l'amenait au sommet a disparu (**−8,4 %**).

**Un bloc FERME ses upvalues à sa fin** (`CLOSE_UPVALS <premier registre du bloc>`, émis par
`compile_block` quand le corps porte une fonction). Les locales d'un bloc meurent à son `end`,
donc les upvalues ouvertes sur elles doivent y être fermées — sans quoi une closure déclarée
dans un `do`/`if`/`while`/`try`/`switch` imbriqué gardait une upvalue ouverte sur un registre
rendu aux temporaires, et l'instruction suivante écrasait la valeur capturée (mesuré : un `do`
rendant `nil` au lieu de `42`). Les deux formes de `for` le faisaient déjà par itération, pour la
même raison. ⚠ **Tout chemin qui QUITTE le corps sans exécuter sa fin** doit refermer là où il
atterrit : `visit(TryCatchStmt)` réémet le `CLOSE_UPVALS` à l'entrée du `catch` (le `throw`), et
`visit(WhileStmt)` en pose deux — sur le chemin du `continue`, placé APRÈS le saut de retour pour
que le tour ordinaire ne paie rien, et à la sortie de la boucle (le `break`). Sans eux, deux tours
d'un `while` partageaient la même case (`10 30 30 40` au lieu de `10 20 30 40` avec un `continue`,
et la closure du dernier tour rendait `{function}` après un `break`). Les deux formes de `for`
avaient ces deux points depuis toujours ; le `while` n'en avait aucun. **Réserver les registres au lieu de
fermer a été essayé et retiré** : la réserve s'accumulait sur tout un fichier et faisait dépasser
le plafond de registres (255 à l'époque, cf. `k_max_reg`). Fermer ne dé-partage rien : deux closures d'un même registre continuent de
voir les écritures l'une de l'autre (figé dans `tests/regressions/`).

**Un temporaire mort ne retient rien** (`CLEAR_REGS`, émis par `compile_stmt_seq`). Un registre n'est pas vidé
quand l'instruction qui l'a utilisé se termine : `global keep = []` construit le tableau dans un temporaire, puis
le recopie dans la globale, si bien que `keep = []` plus tard laissait l'ANCIEN tableau (140 Mo dans le cas
mesuré) tenu par ce temporaire, tant qu'aucune instruction n'en réécrivait la case. Un cadre qui dure autant que
le programme — le premier niveau sous une boucle graphique — ne la réécrit jamais ; un programme sans fenêtre,
lui, finit par le faire, et ne montrait rien. Le compilateur émet donc un `CLEAR_REGS` sur les temporaires de
chaque instruction **qui s'exécute une fois par appel** : le premier niveau et les fonctions qui portent une
boucle, hors du corps d'une boucle (le tour suivant réécrit ses temporaires) et hors des instructions qui portent
une fonction. Les fonctions sans boucle (`fib`) n'en paient rien. ⚠ Le premier niveau ne passait PAS par
`compile_stmt_seq`, l'endroit où se pose le nettoyage : il y passe désormais. Mesuré
(`icount.sh` et les huit autres scripts de `bench/`, avant → après) : de −1,15 % à +0,40 %, sans tendance, donc
neutre. Mutation vérifiée : sans l'émission du `CLEAR_REGS`, `tests/regressions/language/temporaries.ol` échoue.
Reste hors de portée : une fonction longue sans boucle propre (elle appelle directement `gfx.run`), et un
temporaire d'une instruction DANS une boucle, borné à la dernière valeur du dernier tour.
⚠ **La dernière instruction d'une fonction à boucle garde son nettoyage, bien que le cadre meure juste après.**
`RETURN` dépile le cadre mais ne vide PAS ses registres : la fenêtre de l'appelé reste peuplée jusqu'à ce qu'un
autre appel la réécrive. Supprimer ce `CLEAR_REGS` a été essayé puis RETIRÉ : `temporaires.ol` échoue (le tableau
reçu comme receveur de `push` au dernier tour reste tenu, 13,8 Mo). Vider la fenêtre au retour réglerait le cas
mais touche `op_RETURN`, le chemin de `fib`.

**« Ce corps porte-t-il une fonction ? » est MÉMOÏSÉ** par l'adresse du corps
(`body_carries_func`). Le parcours est récursif et la même question est posée trois à quatre
fois par construction englobante (`compile_block`, la fermeture de portée, `keep_captured_regs`,
le test d'aliasage), si bien que le coût croissait avec la profondeur d'imbrication. Un script
très imbriqué compile en 14,3 M instructions au lieu de 26,3 M (**−45,6 %**, mesuré). La clé
n'est valide que pour UNE compilation → membre du compilateur, jamais un cache statique.

**Une fonction déclarée dans un BLOC vit dans un registre local**, au niveau supérieur comme
dans une fonction : le critère est `local_regs_.count(nom)` (« ce nom a-t-il un registre ici »)
et non « suis-je dans une fonction » — `collect_locals` réserve un registre pour un `func` d'un
bloc, y compris au niveau supérieur. L'autre critère compilait un `func` d'un `do` de premier
niveau comme un global tout en le liant comme une locale, et son registre restait vide.

## Boucle `for` (implémentation)

> Syntaxe et sémantique (formes numérique/itérateur, valeur primaire, step) : voir `grammar.ebnf` (`forStmt`).

**Désucrage** : `for i = a, b[, step]` est réécrit par le parser en `for i in [a;b[;step]]` (RangeExpr inclus aux deux bornes). Il n'existe qu'un nœud AST : `ForIterStmt`.

**Portée des variables de boucle** : `var1`/`var2` sont **locales à la boucle** — pas collectées par `collectLocals` ; le compilateur les lie dans `local_regs_` le temps du corps puis **restaure** l'ancienne liaison (ou la supprime) → pas de fuite après la boucle (y référer = « undeclared variable »), une variable externe de même nom est masquée puis restaurée. Recyclage des registres : si `bodyHasFunc(body)` (une closure du corps peut capturer la variable via upvalue ouverte), les registres de boucle restent **réservés** après la sortie pour ne pas être réécrits (closures → valeur finale, cohérent) ; sinon ils sont recyclés. La réserve couvre **aussi les locales du corps** (`keep_captured_regs` garde le plus haut de la réservation de boucle et de celle que `compile_block` a posée) : elles sont capturables comme la variable de boucle, et les redescendre au niveau des seules variables de boucle rendait leur registre aux temporaires — l'appel suivant écrasait alors la valeur sous une upvalue encore ouverte (cas figé dans `tests/regressions/`).

**Une variable par ITÉRATION** : quand `body_has_func(body)` est vrai, les deux boucles émettent `CLOSE_UPVALS <premier registre du bloc>` en **deux points** — à l'adresse où reboucle l'itération (donc aussi la cible des `continue`) et à l'adresse de sortie (fin normale, itérateur épuisé, `break`). Fermer une upvalue la fige dans sa valeur et la **retire** de `frame.open_upvals` ; `MAKE_CLOSURE` n'en réutilise donc plus pour ce registre et le tour suivant en crée une neuve → chaque closure garde la valeur de SON tour (modèle Lua 5.4 / `let`). Deux closures d'un même tour continuent de partager la variable (une seule upvalue par registre et par tour). Aucune instruction n'est émise quand le corps ne contient pas de fonction, donc **aucun** coût pour les boucles ordinaires. `close_upvals()` (tout le frame, chemin CHAUD des retours) et `close_upvals_above(seuil)` restent **deux fonctions distinctes** : les fondre grossissait le code de `RETURN` et coûtait 5 % sur `bench_fib` (30 M de retours), mesuré, pour un partage de trois lignes.

**Chemin rapide numérique** (`compileNumericFor`) : déclenché quand `iter_expr` est un **RangeExpr littéral inclus aux deux bornes** (`incl_left && incl_right`) avec **1 variable** — couvre `for i = a, b[, step]` et `for i in [a;b]`. Pas de `Range` ni d'itérateur ni de dispatch virtuel.  
- 3 registres consécutifs `ctl/ctl+1/ctl+2` = `i / limite / pas`.  
- `FOR_PREP ctl, →sortie` : valide (nombres, pas≠0), fige le type (tout int → int64 ; sinon tout converti en double) ; si la boucle est vide → saute à la sortie ; sinon **tombe dans le corps** (1re itération, `i` non pré-décrémenté → pas de wrap à la borne basse). **Chemin int** : calcule une fois le **compteur de tours restants** `(limite − i)/pas` en arithmétique non signée (sûr au débordement) et le stocke dans `R[ctl+1]` (à la place de la limite, désormais inutile).  
- `FOR_LOOP ctl, →corps` : **chemin int** : si le compteur `R[ctl+1] ≠ 0` → le décrémente, `i += pas`, saut vers le corps ; sinon sortie. Plus de garde anti-débordement ni de comparaison de limite par tour (le compteur garantit que `i+pas` reste dans la plage). **Chemin float** : `i += pas` puis comparaison de limite (`≤` si pas>0, `≥` sinon).  
- **Alias de la variable** (`loopBodyAliasSafe`) : si le corps n'écrit jamais `i` (pas de réassignation, pas de lambda, pas de structure imbriquée), `var1` est aliasée sur `ctl` → **pas de copie par itération**. Sinon un registre séparé `var_reg` reçoit `i` via un `MOVE` en tête de corps à chaque tour (compteur isolé → modifier `i` dans le corps n'affecte pas l'itération). La règle « rejeter toute structure imbriquée » empêche aussi la corruption des boucles `for` imbriquées (l'externe n'est pas aliasée). Gain mesuré : ~−24 % sur la boucle `s += i` 10M.  
Les ranges ouverts (`[a;b[`, `]a;b]`…) et `for k,v in …` gardent le chemin itérateur ci-dessous.

**Itérateur** (`for [k,] v in expr`) : `MAKE_ITER` crée l'itérateur (MapIterator snapshot, ArrayIterator ref, ou RangeIterator), stocké dans `[block+0]`.  
- 2 vars : `FOR_ITER_NEXT` → `[block+1]`=key, `[block+2]`=val. 3 registres + 1 temp source.  
- 1 var  : `FOR_ITER_NEXT1` → `[block+1]`=primary (la valeur pour un tableau ou un intervalle, la clé pour une map ; c'est `next_primary` de chaque itérateur qui le décide). 2 registres + 1 temp source.  
`var1`/`var2` sont aliasées directement sur `[block+1]`/`[block+2]` (pas de copie : `FOR_ITER_NEXT` les réécrit à chaque tour → modifier la variable dans le corps est sans effet).  
⚠ `Iterator::primary_is_val()` n'est appelée par personne (le choix valeur/clé est dans `next_primary`) et reste déclarée : la retirer des quatre itérateurs a été essayé et **coûte +0,86 %** d'instructions sur le script `map` d'`icount.sh`, sans changer aucun chemin que ce script exécute (`fib` et `loop` neutres). Placement du code de `run_goto`, mesuré — ne pas la retirer sans une idée qui ne le déplace pas.

## Type range (implémentation)

> Notation d'intervalles `[a;b]` / `]a;b[` / step / first-class : voir `grammar.ebnf` (`rangeLit`).

`MAKE_RANGE` (opcode ABC) : A=dest, B=base (start=R[B], end=R[B+1], step=R[B+2] si has_step), C=flags (bit0=incl_right, bit1=has_step). L'ajustement open-left est émis par le compilateur via ADD avant MAKE_RANGE.  
`T_RANGE = 12` — Range* ref-counted avec `{start, end, step, incl_right}` (entiers uniquement).

## Type map (implémentation)

> Syntaxe littérale JSON-like, accès `m["k"]` / `m.k`, sémantique : voir `grammar.ebnf` (`mapLit`, `indexAssign`).

Implémentation : `Map { robin_hood::unordered_map<Value,Value,ValueHash,ValueEqual> dict; int refcount; }` — hashmap **`robin_hood`** (mono-header vendorisé `libs/robin_hood.h`, même lib que le `StringTable` ; variante *node* car `Value` n'est pas trivialement copiable), ref-counted, recyclé via `MapPool`. Une instance de classe range ses champs dans des cases à part (cf. « Les instances ont une FORME »).  
Clés de tout type Value (ValueHash/ValueEqual : INTEGER(1)==FLOAT(1.0), strings par pointeur).  
Sémantique de copie : référence comptée (partage de la même map, pas clone).  
`isFalsy(map)` → `mapSize() == 0` (« le vide est faux » ; une instance sans champ reste truthy : cf. « La classe d'un objet est un EMPLACEMENT »). Idem `isFalsy(array)` → `arraySize() == 0`.  
Itération via `MapIterator` (snapshot au moment du `for`) — ordre non garanti.  
Opcodes : `NEW_MAP`, `GET_INDEX`, `SET_INDEX`.

## Passage par référence (`ref`, implémentation)

> Syntaxe et sémantique : voir `grammar.ebnf` (`refExpr`).

`ref x` est **désucré par le parser** (`parser.cpp`, `ref_expr`) en l'arbre de
`{__ref: true, get: func() return x end, set: func(v) x = v end}`. Conséquence :
**aucun type, aucun opcode, aucune ligne dans `ast.h`, le compilateur ou la VM** — ce
sont les upvalues qui font tout le travail, y compris la capture d'une locale.

- Le paramètre du setter s'appelle `__ref_v` : avec `v`, `ref v` générait
  `func(v) v = v end`, une écriture sans effet (cas figé dans `tests/regressions/`).
- Le getter et le setter ont chacun leur propre arbre d'accès (`make_access(n)`) : un
  `unique_ptr` ne se duplique pas.
- `__ref` sert à la VALIDATION côté natif : une map avec `get`/`set` n'est pas forcément
  une référence (le module `data` en a). Helpers `is_ref`/`ref_get`/`ref_set` dans
  `module_utils.h`.
- Cible = nom ou chemin de champs. L'indexation est refusée : le chemin étant réévalué à
  chaque accès, `ref t[i]` suivrait les changements de `i`.
- `ref` est un **mot-clé réservé** : il ne peut plus servir de nom de variable (une
  occurrence de `syntax.ol` a dû être renommée).

## Type enum (implémentation)

> Syntaxe, numérotation et sémantique : voir `grammar.ebnf` (`enumDecl`).

**`Enum.MEMBRE` est un CHARGEMENT DE CONSTANTE** quand le compilateur connaît la valeur
(`fold_enum_member`, compiler.cpp) : une lecture coûtait un `GET_INDEX` avec sa recherche
dans la map, soit **118 instructions de plus par lecture** (mesuré : une boucle de 300 000
tours lisant deux membres passe de 147,3 M à 76,4 M, −48 %). Le figeage n'est appliqué
qu'aux enums qui n'ont qu'une valeur possible pour tout le programme, et **quatre
conditions** sont exigées, chacune pour un cas réel :
- **déclaré une seule fois** — deux `enum E` sous le même nom n'ont pas de valeur unique ;
- **jamais réaffecté** — le gel porte sur le CONTENU, pas sur le nom, donc `E = 5` est légal
  (figé dans `tests/regressions/`) ;
- **déclaré là où l'instruction s'exécute à COUP SÛR**, c'est-à-dire au premier niveau du
  programme. Un `enum` dans une fonction ou sous un `if` peut ne jamais s'exécuter, et le
  figeage rendrait alors une valeur à du code qui échouait sur un enum `nil`. Un `import`
  étant aplati dans un `BlockStmt`, qui lui s'exécute, les enums d'un module sont figés ;
- **non masqué au point de lecture** — une locale ou une upvalue du même nom est une autre
  variable, et lire son champ reste une vraie recherche.

Le figeage est **par MEMBRE** : un enum portant un tableau ou une fonction garde une vraie
recherche pour ceux-là et fige les autres. Les valeurs sont relevées quand la déclaration
est COMPILÉE, donc seul le code compilé ensuite en profite — une lecture placée avant
échoue comme avant. Le repli est silencieux et correct : rien ne casse quand une condition
manque, seule l'économie disparaît.

Un enum **est une map** (`T_MAP`), distinguée par `Map::kind == Map::ENUM`. Pas de tag
dédié : en LECTURE (`GET_INDEX`, `MAKE_ITER`, `isFalsy`, `len`, affichage) un enum se
comporte exactement comme une map et **aucun de ces chemins ne connaît les enums**.

- `kind` (uint8_t) loge dans le trou d'alignement après `refcount` → `sizeof(Map)`
  inchangé (80 o, mesuré). Une troisième valeur, `Map::MODULE`, marque la racine d'un module
  natif — sans rapport avec l'enum, cf. « Accès membre : GET_INDEX, pseudo-méthodes… ».
- La garde est dans **`op_SET_INDEX` seul** : toutes les écritures d'un script y passent
  (`E.A = v`, `E[k] = v`, alias, suppression par nil). Le chemin de lecture et son inline
  cache ne paient rien. Coût mesuré sur 5 M d'écritures indexées : +1,4 %, sous la
  sensibilité à la disposition du code (±7 %).
- `Map::set` natif n'est PAS gardé : c'est lui qui construit les modules, et le
  remplissage de l'enum lui-même passe par `SET_INDEX` **avant** le scellement.
- `SEAL_ENUM` est émis en DERNIER par `visit(EnumDeclStmt)` — après le remplissage, dont
  les valeurs peuvent être des appels de fonction.
- `MapPool::acquire`/`release` remettent `kind = PLAIN` : sans ça une map recyclée
  ressortirait gelée (même piège que `version`, cf. invariant ci-dessous).
- Le compilateur tient `enum_names_` (enums sous nom simple) et refuse dès la compilation
  une écriture dont la cible est visiblement l'enum → message nommant l'élément. La VM
  rattrape les chemins indirects avec un message générique.
- Le gel est **superficiel** : un objet/tableau contenu dans l'enum reste modifiable.

**Invariant pools (`MapPool`/`ArrayPool`/`ArrayIteratorPool`/`ClosurePool`/`UpvaluePool`) — RÉ-ENTRANCE** : `release()` doit vider (`data.clear()`/`items.clear()`/`release_upvals()`/`val = Value()`) **AVANT** de tester la capacité `n < CAP`, puis relire `n`. Le clear libère les entrées, et une entrée map/array/closure **ré-entre** le pool (`release` → `buf[n++]`) → `n` peut grandir pendant le clear. Tester `n < CAP` *avant* le clear puis faire `buf[n++]` avec le `n` à jour écrit `buf[CAP]` (= `&n`) et corrompt la free-list (bug du crash au re-run corrigé). Ne jamais remettre le test de capacité avant le clear.
⚠ `mem()` sous Valgrind (memcheck) peut rendre 0 : `assert(mem() > 0)` de `tests/regressions/` y échoue, AVANT comme APRÈS l'ajout de `ClosurePool`/`UpvaluePool` — vérifié sur les deux binaires. C'est l'allocateur remplacé par Valgrind qui fausse la lecture, pas un bug du moteur ; la suite qui compte (`tests/run.sh`, natif) n'y est pas exposée.

## Accès membre : `GET_INDEX`, pseudo-méthodes et inline cache

**Résolution.** `GET_INDEX` traite quatre familles de receveurs :
- **map / classe** : data PROPRE d'abord, puis la chaîne (la classe d'une instance, la classe parente d'une classe) via `proto_chain_rest()` — séparé de `proto_chain_get()` pour ne consulter la data propre qu'**une** fois.
- **chaîne** : membre du module `string` (`string_module_`).
- **tableau** : membre de `array_module_` (`len`, `push`/`enqueue`, `pop`, `dequeue`, `insert`, `delete`, `remove`, `indexOf`, `has`, `copy`, `repeat`, `concat`, `first`, `last`, `reverse`, `shuffle`, `clear`, `map`, `filter`, `reduce`, `sort`, `join`). Un champ absent est une **erreur** (`array has no field '…'`), pas `nil`. Ces maps sont construites **une fois** au démarrage — plus de chaîne de `strcmp` reconstruisant une closure par accès.
- **pseudo-méthodes des maps** (`len`, `keys`, `values`, `has`, `delete`, `copy`, `clear`, module `map`, `map_module.cpp`) : un **repli tout-froid** (rien trouvé dans la data propre ni la chaîne, et jamais tenté sur une **instance** — `!is_instance(obj)`, même restriction que `len` a toujours eue) — cherché dans `map_module_` via `module_member()`, comme `array_module_`/`string_module_`. Ça ne peut pas être une simple entrée de map servie par lookup, puisqu'une entrée définie par la map elle-même doit toujours gagner (`{len: 42}.len == 42`).

**Injection de `self` (`CALL_METHOD`)** : instances, chaînes, tableaux → `self` injecté sans condition (fermés : rien d'autre ne peut vivre sous `arr.foo`, `SET_INDEX` refuse même une clé de tableau non entière). Maps → **non** en général (un module ne se reçoit pas : `math`, `string`, `gfx`… SONT des maps), **sauf** quand la fonction résolue est l'une des pseudo-méthodes du module `map`, reconnues par **pointeur** (`is_map_module_fn`, map_module.h) — jamais par le type du receveur, ce qui protège `{f: math.sin}.f(0)` (une map qui range un builtin SANS RAPPORT reste appelée telle quelle, `math.sin` n'étant aucune d'elles).
⚠ **Sans exclure aussi un receveur MODULE (`recv.mptr->kind != Map::MODULE`), `map.len(m)` casse** : `len` est une clé RÉELLE du module `map` (trouvée dans sa data propre, pas par le repli), donc `map.len(m)` s'analyse comme un appel de méthode SUR `map` — sans cette garde, `self` s'injecte avec `map` (ses pseudo-méthodes en guise de clés) et `m` glisse en second argument non désiré ; `map.len(m)` rendait alors `map.len()` (le nombre de ses clés) au lieu de `m.len()`. Régression réelle, débusquée en écrivant les tests plutôt que devinée — bissectée puis figée dans `tests/regressions/`.

**`Map::kind == MODULE`** (`collections/map.h`) marque la racine d'un module (posé une fois par `make_builtin_module`), et sert en DEUX endroits seulement : ce garde-fou de `CALL_METHOD`, et `Value::type_name` (`typeof(math)` rend `"module"`, `typeof({})` rend `"map"`). Ce n'est **pas** un tag de `Value` — `is_map()` reste vrai partout ailleurs (`proto_chain_get`, le `switch` de retain/release, `SET_INDEX`…) — et ça ne se propage **jamais** à ce qu'un module contient, ce qui est tout l'intérêt : un tag DISTINCT (`T_MODULE`) a été essayé pour ce même problème et supprimé le 20/07 après quatre correctifs en chaîne (une instance `Color` tenue par un module perdait son identité propre, un marquage récursif puis limité à la racine, des vérifications `Color` du module graphique qui testaient le mauvais tag…) — un module n'est pas fermé comme un tableau, il doit pouvoir contenir n'importe quelle valeur, donc la distinction ne peut PAS vivre dans le tag sans se répercuter partout où ce tag est testé. `kind` reste sur l'OBJET map racine, jamais sur ce qu'il référence, donc rien de tout ça ne se reproduit.

Mesuré (`bash bench/icount.sh`, avant/après ce changement) : `fib` −2,9 %, boucle +0,0 %, map −0,2 % — aucune hausse, les deux écarts non nuls restant sous le bruit de disposition (±7 % constatés sur `fib`). Le repli, désormais une recherche dans `map_module_` au lieu d'une seule comparaison de pointeur, reste un chemin FROID (rien trouvé ni dans la data propre ni dans la chaîne) : son coût ne se voit sur aucun des trois repères.

**Inline cache monomorphe** (`VM::gicache_`, un slot par instruction, dimensionné sur `ch->code.size()`) : mémorise `{Map*, version, clé internée → emplacement}`. Hit = même map + version inchangée + même clé ⇒ valeur rendue sans lookup.
- La valeur cachée est un **pointeur NON possédant** (`const Value*` via `Map::find_ptr`) : un hit implique une version inchangée, donc la map contient toujours l'entrée et garde la valeur vivante. Posséder une copie retenait l'objet longtemps après sa libération par le script (mesuré : ×2 sur l'empreinte avec un gros tableau).
- **Copier avant d'écrire** : `Value tmp = *c.val;` puis `regs[base+A] = std::move(tmp)`. Le registre destination peut aliaser l'objet (`m = m.inner`) et détenir sa dernière référence : `regs[A] = *c.val` libérerait la map avant de lire l'union source (`operator=` retient puis relâche, mais lit après). Bloc fermé **avant** `NEXT()` (règle computed-goto).
- **Ne cache que les hits sur la data PROPRE** de l'objet : la validité ne dépend alors que de `(mptr, version)`, y compris pour une instance. Les résolutions **via la chaîne** ne sont pas cachées (muter la classe ne bump pas la version de l'instance). Ne **jamais** conditionner le remplissage par `is_instance()` : ce test fait un lookup `__class__`, donc un coût par accès (régression mesurée).
- ⚠ **Cacher la descente de chaîne a été ESSAYÉ deux fois et RETIRÉ les deux fois, mesure à
  l'appui.** L'idée est tentante — une méthode vit sur la classe, donc `obj.methode()` rate le
  cache à chaque appel — mais elle ne rend rien. (1) Entrée validée sur `(instance, version)` **et**
  `(classe, version)` : **+1,43 %** sur `bench_classes`, parce qu'un repère (comme un vrai
  programme) crée une instance NEUVE à chaque tour et la mute (`self.x = x` incrémente sa version),
  si bien qu'une entrée indexée sur l'instance ne peut jamais être touchée — on ne paie que le
  remplissage. (2) Entrée indexée sur la CLASSE, l'absence dans la data propre étant déjà établie
  par la recherche qui précède : **+0,26 %** sur `bench_classes`, +0,27 % sur `bench_objects`,
  +0,00 % sur `invaders`. La descente coûte une recherche de la classe puis une du nom dans la
  classe ; la validation d'une entrée coûte autant. C'est la FORME (ci-dessous) qui a changé ce
  bilan : elle prouve l'absence du nom dans l'objet sans aucune recherche.
- **Les instances ont une FORME (`Shape`, `collections/map.h`) : les noms de leurs champs, dans
  l'ordre d'ajout, partagés par toutes les instances qui les ont reçus dans le même ordre**. Une
  instance (une map qui a reçu sa classe VIDE, par `set_class`) range ses champs dans `slots`, et
  son dictionnaire `dict` reste vide ; la racine des formes appartient à la classe
  (`root_shape`), donc une forme implique sa classe. Le cache de `GET_INDEX` retient alors
  `(forme, case)` pour un champ propre, et `(forme, classe, layout de la classe, valeur)` pour une
  méthode trouvée DANS la classe même — une méthode héritée de plus haut n'est pas mise en cache,
  il faudrait surveiller les classes intermédiaires. Une entrée sert ainsi tous les objets d'une
  forme, là où l'ancienne manquait sur chaque objet neuf. Mesuré (`opcost.sh`, instructions par
  opération) : lecture d'un champ sur des objets différents 137 → 70, appel de méthode 778 → 555,
  écriture d'un champ 119 → 101, mais lecture répétée sur UN objet 65 → 73 ; `entities` −12,3 %,
  `map` +0,28 %, `fib` et `loop` ±0,01 % ; en temps, `classes` −7,9 % et `entities` −12,7 %.
  Une instance QUITTE sa forme (retour au dictionnaire, `leave_shape`) sur une écriture de `nil`,
  une clé qui n'est pas une chaîne, plus de 32 champs, ou au-delà de 4 096 formes pour SA classe
  (un plafond par classe et non par processus : le playground enchaîne les programmes dans un même
  moteur) : les formes ne sont jamais libérées (un pointeur de forme n'est donc jamais réutilisé
  par un autre), et une case ne tient jamais `nil`. `dict` est PRIVÉ : tout parcours d'une map passe
  par `for_each` et `size()`, qui répondent pour les deux rangements. `sizeof(Map)` passe de 104 à
  144 octets.
  ⚠ **Un second appelant de l'insertion de robin_hood la fait sortir de `Map::set_dict`** (« growth
  exceeds early-inlining-insns divided by number of calls ») : `leave_shape` passe donc par
  `set_dict` et non par `dict.emplace`, qui coûtait +1,4 % sur `map` ; le chemin des formes est hors
  ligne (`set_shaped`) pour la même raison.
  ⚠ **Un cache d'ÉCRITURE par forme dans `SET_INDEX` a été essayé puis RETIRÉ** : −9 instructions
  par écriture seulement, et la boucle reprenait +1,39 % (l'allocation de registres de `run_goto`).
- Deux compteurs, tous deux tirés de `++g_map_epoch` (époque globale monotone, donc insensibles à la réutilisation d'adresse) : `Map::layout` bouge quand une entrée APPARAÎT ou DISPARAÎT (et au recyclage dans `MapPool::release`) — c'est lui que lit le cache, puisque seul cela déplace un emplacement ; `Map::version` bouge à CHAQUE `Map::set`, écrasement en place compris — c'est lui que lisent les consommateurs du CONTENU (le cache de caméra de `graphics3d.cpp`). Écraser une valeur en place laisse donc le cache de `GET_INDEX` valide, et le prochain accès lit la nouvelle valeur.
- `module_member()` (vm.h) applique le même cache (validé sur `layout`) aux maps de module `string_module_` et `array_module_`, qui sont aussi les modules GLOBAUX `string` et `array` : un script peut y ajouter ou y remplacer un membre (`array.len = …` change `a.len()` partout), et le cache le voit. Hit systématique après le premier passage.
- **Le lien d'une map vers la suite de la chaîne est un EMPLACEMENT (`Map::proto`), pas une entrée de ses données, et AUCUN script ne peut le lire ni l'écrire** : la classe pour une instance, la classe parente pour une classe. Le nom d'une classe en est un autre (`Map::class_name`, un `uint16_t` logé dans le trou d'alignement après `kind`, id d'un registre de noms dans `map.cpp` : 65 535 noms DISTINCTS au plus). Ces trois informations furent d'abord des clés (`__class__`, `__parent__`, `__name__`) que n'importe quel script ou texte JSON pouvait remplir : le moteur lisait alors l'entier de `m["__class__"] = 5` comme un pointeur de map, et `A.__parent__ = A` faisait tourner la recherche en rond (SIGSEGV, constatés). L'emplacement a d'abord été protégé par une écriture gardée (`set_class_checked`) puis la mécanique a été **supprimée du langage** (décision de l'utilisateur : elle ne doit pas être visible) : ces trois noms sont aujourd'hui des clés comme les autres, rangées avec les champs, qui ne changent rien à la chaîne. Seul le moteur remplit les emplacements (`Value::make_class(nom, parent)`, `Value::set_class` par `instantiate_class` et `MapBuilder::klass`), donc ils sont nil ou une classe PAR CONSTRUCTION et aucun lecteur ne vérifie ; un parent existe avant son enfant, donc **aucun cycle n'est possible**, et `NEW_CLASS` refuse un parent qui n'est pas une classe. Il n'existe plus de chaîne de prototypes de maps (`{__class__: base}`). Une instance n'a pas de clé pour sa classe (`len`, itération, `json.stringify` ne la voient pas) et reste VRAIE même sans champ (`is_falsy_cold`). Un module natif qui crée une instance pose sa classe par `set_class`/`klass`, jamais par `map_set("__class__", …)`, qui créerait un champ que personne ne lit. `sizeof(Map)` est passé de 88 à 104 octets (le lien de classe), puis à 144 avec les formes.
  La classe se demande par `classOf(obj)` (la classe, ou nil) et `instanceOf(obj, Classe)` (le long de la chaîne des classes parentes, `Value::is_instance_of`), deux membres de `core` (core_module.cpp) ; le module `gfx` s'en sert aussi pour reconnaître un `Quat`, là où il comparait le nom de la classe. ⚠ Un builtin écrit son résultat dans `args[0]` : `classOf` copie la classe AVANT `ret`, sinon un objet temporaire dont c'était la dernière référence est libéré sous la référence qu'on rend. Le module `palette` partage la classe `Color` GLOBALE (les membres de `core` sont posés AVANT la construction des modules), sans quoi `instanceOf(palette.RED, Color)` était faux. ⚠ **`is_instance` ne reconnaît que les MAPS** (`v.is_map()`) : une classe fille a un lien non nil, et la compter comme instance enverrait `C + 1` vers le `__add` de son parent (figé dans `tests/regressions/language/classes.ol`).
  **Mesuré (`bash bench/icount.sh`, avant → après le passage du parent et du nom en emplacements)** : `fib` −0,00 %, boucle −0,00 %, map −0,86 %, et −5,5 % sur un programme de classes (le parent se lit dans l'emplacement, plus par une recherche de `__parent__`). ⚠ **Le gestionnaire `NEW_CLASS` doit garder `make_class` EN LIGNE** : le sortir dans une fonction (`noinline`, avec ou sans la vérification du parent) coûtait **+1,9 % sur `fib` et +3,5 % sur la boucle** — 3 instructions par tour, dans `run_goto`, pour des scripts qui ne déclarent aucune classe (même mécanisme que `LEN` et `SWITCH`). Seul le refus du parent est hors ligne (`refuse_parent`, `noreturn`). Il encode le nom en `Bx` (constante décalée d'un cran, bit de poids faible = un parent est en `R[A]`) : aucun opcode de plus.
  **Mesuré** : −11,8 % d'instructions sur un programme d'objets (instanciation, héritage, méthodes, `__add` ; 270,1 M → 238,3 M) — le test d'instance n'est plus une recherche de hachage. ⚠ Et un piège de GCC : avec un corps aussi petit, `has_class_link` (la moitié hors ligne de `is_instance`) faisait réallouer les registres de `run_goto` (**+0,61 % sur `fib`**, deux instructions par appel, pour un chemin que `fib` ne prend jamais) ; ni `noinline`, ni déplacer le code de `GET_INDEX`/`SET_INDEX`, ni le champ `class_key_` n'y changeaient rien — c'est l'inférence interprocédurale de registres, et `[[gnu::noipa]]` sur la fonction la supprime (fib +0,03 %). Trouvé en bissectant les fonctions de `vm.cpp` une à une. **Fusionner `is_instance` et `has_class_link` en UNE fonction hors ligne a été essayé puis RETIRÉ, mesure à l'appui** : le test de type doit rester en ligne, sinon une comparaison de deux flottants paie un appel pour s'entendre répondre « non » (mandelbrot **+4,4 %** d'instructions, classes **+0,9 %** ; en ligne et fusionnée, `fib` +0,58 %). Cacher la moitié hors ligne dans une lambda `noipa` DANS `is_instance`, pour n'avoir qu'un nom, a aussi été essayé : `fib` +0,29 %, classes +0,45 %. Le découpage en deux fonctions est voulu.
- **Piège d'aliasing** : le registre destination peut aliaser celui de l'objet (`A==B`) ou de la clé (`A==C`). Capturer `obj.mptr` / `key.sptr` **avant** toute écriture de `regs[base+A]` — les lire après donne la valeur écrasée (le cache ne se remplissait jamais).

## Type booléen (implémentation)

> Syntaxe et sémantique (étanchéité, « le vide est faux ») : voir `grammar.ebnf` (`BOOL`).

`T_BOOL` est un tag **non ref-compté**, donc placé **avant** le pivot `T_STRING` : rangé
après, `tag < T_STRING` l'aurait cru ref-compté et `retain()` aurait déréférencé un
pointeur bidon. Son ajout a décalé `T_STRING` et les sept types comptés d'un cran — sans
risque, aucun bytecode n'étant sérialisé sur disque.

- **Fabrique explicite** `Value::make_bool(bool)`, et surtout PAS de constructeur
  `Value(bool)` : avec `Value(int64_t)` et `Value(double)` déjà présents, il ferait de
  `Value(0)` un booléen par conversion implicite silencieuse.
- **Producteurs** : `NOT`, `AND`, les six comparaisons, les trois sites de
  `negate_result` (RETURN), les littéraux (`BoolExpr`), et les prédicats natifs
  (`math.isNan`/`isInf`, `keyboard.isDown`, `data.has`, `gfx.isOpen`/`isVisible`,
  `webcam.isOpen`, `tween.isDone`, champ `enabled` d'une `Light`).
- **Étanchéité tenue en UN point** : `VM::as_double` (vm.h) refuse le booléen comme il
  refuse `nil`. Toute l'arithmétique et toutes les comparaisons d'ordre y passent, donc
  aucun opcode n'a eu à changer.
- **Égalité** : `values_equal` teste les DEUX côtés (`av.is_bool() || bv.is_bool()`).
  N'en tester qu'un laissait `false == false` tomber dans le cas par défaut et répondre
  FAUX — cas réellement rencontré, figé dans `tests/regressions/`.
- **Clés de map** : `ValueHash`/`ValueEqual` ont leur cas `T_BOOL`, et le hash est décalé
  d'une constante pour que `true` ne collisionne pas avec l'entier 1. Le couple
  INTEGER/FLOAT reste volontairement confondu ; le booléen, non.
- **`is_falsy`** garde toutes ses règles (« le vide est faux ») et gagne le test booléen
  **en tête** : les comparaisons rendant désormais des booléens, c'est le cas le plus
  fréquent sur le chemin chaud de `JUMP_IF_FALSE`.
- `math.isNan`/`isInf` ont leur propre macro `MATH1_BOOL` : `MATH1` passe par `num_value`,
  qui rendrait un nombre.
- **Hors périmètre, à demander** : conversion `bool(v)` (`not not v` en tient lieu).

## Type entier natif (implémentation)

> Règles de promotion (INT/FLOAT) et littéraux : voir `grammar.ebnf` (`additive`, `NUMBER`).

Les littéraux entiers (`42`, `1_000`) sont stockés comme `int64_t` (struct taguée, T_INTEGER).  
Les opcodes arithmétiques/comparaison dispatchent sur le tag (INT op INT → INT ; promotion FLOAT sinon ; DIV → FLOAT).  
Overflow int64 → wrapping silencieux (comportement x86-64).  
`Value` = 16 octets (tag 1 o + pad 3 o + str_hash 4 o + union 8 o).

## Représentation de Value

Struct taguée (16 octets) — layout :

```
offset 0   : Tag      tag       (enum : uint8_t — un uint8_t peut aliaser tout octet, et chaque écriture de registre forçait run_goto à relire ip et ch : fib −2,1 %, boucle −5,2 % avec code/constantes en locales ; ⚠ un troisième local pour `ch->funcs` a été essayé puis RETIRÉ : boucle +1,38 % pour 1 à 6 instructions gagnées par appel)
offset 1-3 : uint8_t  _pad[3]
offset 4-7 : uint32_t str_hash  (hash contenu, valide uniquement T_STRING)
offset 8-15: union { int64_t ival; double dval; InternedStr* sptr; Map* mptr; Array* aptr; Iterator* iptr; Closure* cptr; Range* rptr; }
```

**Ordre des tags = invariant de perf** : tous les types **non ref-comptés** d'abord (0..5, booléen compris), puis le pivot `T_STRING` et tous les **ref-comptés** contigus (6..13). Ainsi `tag < T_STRING` sépare en **un seul test** les valeurs sans gestion mémoire (nil/int/float/function/builtin/bool) de celles à retain/release (`Value::retain()`/`release()`). Tout nouveau type ref-compté doit être ajouté **après** le pivot, tout type non compté **avant**.

| tag        | valeur (uint8_t) | union actif | plage / note        |
|------------|-----------------|-------------|---------------------|
| T_NIL      | 0               | —           | non ref-compté      |
| T_INTEGER  | 1               | ival (int64_t) | ±2^63            |
| T_FLOAT    | 2               | dval (double) | IEEE 754 double   |
| T_FUNCTION | 3               | ival (int64_t, = func_idx) | index dans chunk.funcs (non compté) |
| T_BUILTIN  | 4               | ival (pointeur natif) | fonction native (non compté) |
| T_BOOL     | 5               | ival (0/1)  | booléen ÉTANCHE, non ref-compté (cf. « Type booléen ») |
| T_STRING   | 6               | sptr (InternedStr*) | **pivot** — ref-counted, str_hash = sptr->hash |
| T_MAP      | 7               | mptr (Map*) | ref-counted     |
| T_ARRAY    | 8               | aptr (Array*) | ref-counted   |
| T_ITERATOR | 9               | iptr (Iterator*) | ref-counted |
| T_CLOSURE  | 10              | cptr (Closure*) | ref-counted, holds func_idx + upvals |
| T_CLASS    | 11              | mptr (Map*) | ref-counted ; même layout que T_MAP, distinct pour CALL_DYN |
| T_RANGE    | 12              | rptr (Range*) | ref-counted ; intervalle entier      |
| T_COROUTINE | 13             | coptr (Coroutine*) | ref-counted ; cf. « Coroutines (implémentation) » |

## Closures / Upvalues

Une fonction qui référence une variable de la portée englobante capture un **upvalue**.

### Structures (`closure.h`)

```cpp
struct Upvalue {
    int refcount = 1;
    bool closed  = false;   // false = ouverte (pointe dans les regs du frame parent)
    int frame_base = 0;     // base du frame parent dans regs[]
    int reg_idx    = 0;     // index dans ce frame
    Value val;              // copie une fois le frame dépilé (upvalue fermée)
};

struct Closure {
    int refcount = 1;
    uint8_t func_idx;
    std::vector<Upvalue*> upvals;
};
```

### FuncProto (`chunk.h`)

```cpp
struct UpvalDesc { bool is_local; uint8_t idx; };
// is_local=true : upval pointe dans les regs du frame direct parent (reg idx)
// is_local=false: upval repris depuis les upvals du frame parent (upval idx)
std::vector<UpvalDesc> upvals;  // dans FuncProto
```

### Frame (`vm.h`)

```cpp
ClosureRef closure;                 // la closure que le cadre exécute (retenue ; ses upvals se lisent dedans, sans copie)
OpenUpvals open_upvals;             // upvals ouvertes créées par ce frame (vecteur alloué à la demande)
```

### Cycle de vie

1. `MAKE_CLOSURE` — crée `Closure{func_idx}`, pour chaque `UpvalDesc` : si `is_local` → crée ou réutilise un `Upvalue*` pointant dans `regs[frame_base + reg_idx]`, si non local → reprend `frame.closure->upvals[idx]`.
2. Upvalue **ouverte** : `GET_UPVAL`/`SET_UPVAL` accèdent à `regs[frame_base + reg_idx]` du frame parent via le pointeur.
3. `RETURN` / `THROW` — ferme toutes les `open_upvals` du frame : copie `regs[base+idx]` dans `uv->val`, pose `closed=true`.
4. Upvalue **fermée** : accès via `uv->val` (le frame parent n'existe plus).

**`Closure` et `Upvalue` sont poolés** (`ClosurePool`/`UpvaluePool`, closure.h), même patron que
`MapPool`/`ArrayPool` — un `new`/`delete` brut à chaque fermeture créée puis relâchée coûtait
environ 4× un appel de fonction ordinaire pour la seule allocation (mesuré : bench isolé, une
fermeture créée puis jamais appelée). `MAKE_CLOSURE` passe par un `ClosureGuard`
(`std::unique_ptr` à déleteur pool-aware) plutôt qu'un `unique_ptr<Closure>` brut, pour que la
capture d'une upvalue qui lève une exception (bytecode incohérent) rende la fermeture partielle
au pool au lieu de la libérer directement — même garantie qu'avant, recyclage en plus.
Gain mesuré sur le benchmark officiel `closures 1M` : **−19,5 %** d'instructions. Le pool n'aide
que le cycle création/destruction RAPIDE : des fermetures gardées vivantes longtemps (empilées
dans un tableau) ne repassent jamais par `release()` pendant la boucle, donc rien à gagner là.

⚠ **Le pool a d'abord coûté `fib` — un script qui ne crée pourtant aucune fermeture — et la cause
n'était pas l'allocation de registres habituelle, mais un détail du C++.** `closure_pool()` et
`upvalue_pool()` étaient des singletons de Meyers (`static X p;` DANS la fonction), donc soumis à
la vérification d'initialisation thread-safe du standard à **chaque appel**. `upvalue_pool()` est
appelée depuis `close_upvals()`, le chemin le plus chaud du moteur (chaque retour de fonction,
boucle vide pour `fib` puisque `open_upvals` y est toujours nul) — la vérification pesait donc sur
CE chemin, que la boucle s'exécute ou non. Mesuré par bissection (13/09 → pool, tourniquet) :
`run_goto` avait grossi de +14,4 % (23 841 → 27 266 octets, tout dans la partie CHAUDE — le
`.cold` n'a bougé que de 79 octets), pour +15,4 % de temps sur `fib` en tourniquet, alors que le
travail réel (icount) n'augmentait que de +2,5 %. Confirmé en reconstruisant avec
`-fno-threadsafe-statics` : `run_goto` redescendait à 25 164 octets et le temps de +15,4 % à +5,1 %.
**Correctif retenu** : les cinq accesseurs de pool (`closure_pool`, `upvalue_pool`, `map_pool`,
`array_pool`, `array_iter_pool`) sont maintenant des **variables `inline` de portée espace de
noms** (C++17) et non des statiques de fonction — initialisées une fois au chargement du
programme, sans vérification à chaque appel, portable sans dépendre d'un drapeau de compilation.
Après correctif : `run_goto` à 24 631 octets (+3,3 % sur le 13/09, contre +14,4 % avec la garde),
`fib` +2,48 % d'instructions (icount, le coût réel du pool) pour +9,9 % de temps — le résidu entre
ces deux chiffres reste sous le bruit de disposition déjà documenté (±7 % constatés sur `fib`).
**Les quatre autres pools portaient le même patron depuis leur création** (`MapPool`/`ArrayPool`
avant même le début de cette série de mesures) sans que ça se voie : `fib` n'appelle ni
`map_pool()` ni `array_pool()`, seul `upvalue_pool()` vit sur SON chemin à elle, via
`close_upvals()`. La leçon n'est donc pas propre à ce pool : un singleton de Meyers appelé depuis
un chemin partagé par tout le moteur coûte à tout le moteur, pas seulement à ce qui l'utilise.

**Vérifié sur les neuf autres benchmarks officiels, dont quatre appellent réellement les pools
concernés** (`objects`→`map_pool`, `array`→`array_pool`, `classes`→`map_pool` via l'instanciation,
`iter`→`array_iter_pool`) : en tourniquet (7 tours), aucun ne montre d'écart dépassant le bruit de
disposition déjà documenté (±4 % au pire, contre ±7 % constatés sur `fib`) — la garde n'y pesait
pas comme sur `close_upvals()`. En instructions (icount, donc hors bruit) l'écart réel est faible
mais mesurable : `array` **−1,17 %**, `iter` **−1,56 %**, `objects` −0,12 %, `classes` −0,17 %.
La différence avec `fib` (+15,4 % de temps) n'est pas une question de correctif manquant — les
cinq accesseurs ont été corrigés ensemble — mais de PART relative : ces quatre benchmarks font un
travail réel important à chaque appel du pool (remplir une map, cloner un tableau), qui noie le
coût de la garde ; `close_upvals()` ne fait QUE cette vérification quand la boucle est vide, donc
la garde y était la totalité du travail au lieu d'une fraction.

### Fonctions imbriquées

- `collectLocals` pré-alloue un registre pour chaque `FuncDeclStmt` trouvé dans le corps de la fonction englobante.
- `visit(FuncDeclStmt)` : si `is_nested` (outer_name non vide) → émet `MAKE_CLOSURE` ou `LOAD_FUNC` dans ce registre local, pas de `STORE_GLOBAL`.
- Appels récursifs à une fonction interne : `resolveUpvalue(callee)` remonte la chaîne de scopes → `GET_UPVAL + CALL_DYN`.
- **Appels récursifs d'une fonction de PREMIER niveau** : ils sont compilés avant que ses upvalues soient connues. Ils sont
  directs (`CALL_FUNC`) sauf si son corps NOMME une locale d'une fonction englobante (`may_capture`, compiler.cpp) ; le
  critère précédent, « le premier niveau a des locales », envoyait toute fonction récursive écrite après un `var` de
  premier niveau par `LOAD_GLOBAL + CALL_DYN` (+26 % sur `fib`, mesuré). ⚠ Un nœud d'AST qui nomme une variable le
  dit par `variable_name()` (ast.h ; aujourd'hui `VarExpr`, `CallExpr`, `AssignStmt`, `IndexAssignStmt`). Défaut vide,
  comme `exported_names` : un nœud nouveau qui l'oublie arrête la compilation sur « internal error: … captures a
  variable that may_capture did not see », la garde qui remplace le plantage d'une fermeture appelée sans ses upvalues.

## Sortir d'une construction : `break`, `continue`, `return`

Un saut qui QUITTE une construction doit la démonter, et le compilateur porte cette
responsabilité — pas la VM. Chaque niveau de `break_patches`/`continue_patches` retient donc
la profondeur de `try` où il a été ouvert (`try_depth`) ; chaque fonction a ses propres niveaux.

- **Un `switch` n'est la cible ni d'un `break` ni d'un `continue`** (décision de l'utilisateur) :
  il n'ouvre aucun niveau, les deux mots désignent la boucle englobante.
- **`break`/`continue` dans une lambda déclarée dans une boucle sont REFUSÉS** : le saut visait
  une adresse du code de la fonction ENGLOBANTE, et le corps de la boucle était purement sauté,
  sans erreur.
- ⚠ **Les `POP_TRY` d'un `return` sont émis APRÈS l'évaluation des valeurs**, jamais avant : le
gestionnaire doit vivre pendant le calcul de ce qu'on renvoie. Émis avant, `return x.champ` écrit
dans un `try` échouait **hors de son propre `try`** — alors que le même code coupé en `var v =
x.champ` puis `return v` était attrapé. Figé dans `tests/regressions/`, dans les trois formes de
retour.

**Sortir d'un `try` émet un `POP_TRY` par bloc quitté** (`pop_crossed_tries` pour
  `break`/`continue`, la même boucle dans `visit(ReturnStmt)` pour `return`). Sans cela le
  gestionnaire restait empilé : une erreur survenue longtemps après la boucle était interceptée
  par lui, et le `catch` s'exécutait une fois par tour effectué. Pour `return`, le compte part du
  **plancher de la fonction** (`try_floors_`, empilé avec `outer_scopes_`), un `return` ne
  quittant que les `try` de SA fonction.
- ⚠ **Pourquoi côté compilateur et non côté VM** : dépiler les gestionnaires morts à chaque
  `RETURN` (le `Handler` porte déjà `call_depth`) coûte **+1,23 % d'instructions sur
  `bench_fib`**, mesuré — pour un test inutile en l'absence de `try`. La version compilateur
  mesure **+0,00 %**.

## Système de classes (implémentation)

> Syntaxe (`class`, `extends`, `super`, méthodes, méta-méthodes) : voir `grammar.ebnf` (`classDecl`, `method`, `superCall`).

### Représentation

- Une classe est une `T_CLASS` (= `T_MAP` à tag distinct) dont les entrées sont ses méthodes, et rien d'autre : son nom (`Map::class_name`, un id du registre de `map.cpp`) et sa classe parente (`Map::proto`) sont des emplacements du moteur, que ni `len`, ni une boucle, ni `map.keys` ne voient.
- Une instance est un `T_MAP` normal dont l'emplacement `Map::proto` pointe vers sa classe (pas une clé : cf. « La classe d'un objet est un EMPLACEMENT »).
- La recherche de propriété/méthode (`GET_INDEX`, `CALL_METHOD`) remonte la chaîne `instance → classe → classe parente` via `protoChainGet`, qui suit partout le même lien `Map::proto`.

### Compilation

- `visit(ClassDeclStmt)` : charge la classe parente dans le registre de destination (s'il y en a une), puis émet `NEW_CLASS` (Bx = constante du nom décalée d'un cran, le bit de poids faible disant qu'un parent est en `R[A]` : aucun opcode de plus, ce qui compte pour `run_goto`) — le gestionnaire refuse un parent qui n'est pas une classe —, puis pour chaque méthode : `compileMethodFunc` + `LOAD_FUNC`/`MAKE_CLOSURE` + `SET_INDEX`.
- `compileMethodFunc` : comme la compilation de `FuncDeclStmt` mais ajoute `local_regs_["self"] = 0`, les paramètres utilisateur commencent à R[1], `n_fixed = 1 + n_params`.
- `visit(MethodCallExpr)` : émet CALL_METHOD avec `argc` = nombre d'arguments explicites.
- **L'expansion multi-valeurs d'une queue (`obj.m(a, ...)`, `obj.m(g())`, `super.m(...)`) est portée
  par le champ `B`, PAS par un opcode dédié.** Un opcode de plus coûtait **+2,99 % d'instructions
  sur `bench_fib`**, qui n'appelle aucune méthode, et le chiffre ne bougeait pas d'un iota en
  déplaçant le gestionnaire : c'est le coût structurel de l'allocation de registres de `run_goto`,
  déjà mesuré pour `SWITCH`. Le même code avec le mode dans `B` rend **+0,20 %**. Le champ était
  libre (toujours 0), et il n'y a qu'un corps à tenir, celui qui décide de l'injection de `self` —
  décision qui ne dépend pas du nombre d'arguments. L'appel OPTIONNEL est exclu de l'expansion, ses
  arguments devant rester non évalués.

### Opcodes

`NEW_CLASS` et `CALL_METHOD` : voir le tableau « Opcodes VM ».

### Le constructeur rend l'OBJET, et c'est le COMPILATEUR qui le décide

Chaque `return` d'un `init` **évalue ses valeurs quand elles peuvent avoir un effet** — une
valeur connue à la compilation est sautée, sinon elle émettrait un `LOAD_K` que personne ne lit
ET ferait monter `reg_count`, que chaque instanciation réserve ensuite (**−1,4 %** sur 200 000
instanciations d'une classe dont l'`init` finit par `return nil`) — puis rend
`self`, qui occupe R[0] d'une méthode d'instance : le compilateur émet `RETURN 0, 1`, y compris
pour le retour implicite de fin de corps (`in_ctor_`, remis à zéro par `FuncScope`, donc une
lambda écrite DANS un constructeur garde sa propre valeur de retour).

La VM n'en sait plus rien. Le drapeau `is_ctor` du frame, la copie de `self` mise de côté et la
réécriture du résultat ont disparu des **trois** chemins de retour et de `push_frame`.

**`push_frame` n'a AUCUN argument par défaut**, et ses dix sites écrivent `-1, -1` en toutes
lettres : ses deux derniers paramètres sont des entiers voisins de sens opposé (`return_dest`, un
registre de l'APPELANT ; `result_base`, où le cadre pose ses résultats), et c'est ce qui rend le
piège ci-dessous possible. Sans valeur par défaut, un paramètre retiré devient une erreur de
compilation à CHAQUE site au lieu d'un décalage muet.

⚠ **Les enveloppes nommées ont été essayées puis RETIRÉES, mesure à l'appui** : trois petites
fonctions (`push_call_frame`, `push_meta_frame`, `push_frame_returning_to`) lisent mieux, mais
coûtent **+1,4 % sur `bench_fib`** — elles changent ce que le compilateur met en ligne dans
`run_goto`. La forme retenue (une fonction, arguments explicites) est à **+0,10 %**, soit neutre.

⚠ **Retirer un paramètre `bool` d'une fonction est un piège silencieux** : deux sites passaient
encore `false` pour l'ancien `is_ctor`, et ce `false` est allé dans `return_dest` — le résultat
d'une méta-méthode partait donc dans le registre 0. Le compilateur C++ ne peut rien y voir, un
booléen se convertissant en entier. Symptôme observé : `E(1) <> E(1)` rendait `true` quand
l'expression servait d'ARGUMENT d'appel, et `false` quand elle était rangée dans une variable
(figé dans `tests/regressions/` par les tests de `__eq`).

### CALL_DYN sur T_CLASS (instanciation)

1. Crée une instance T_MAP, pose son emplacement de classe.
2. Cherche `init` via `protoChainGet`.
3. Si trouvé : décale les args d'un cran pour insérer `self` en R[0], pousse un frame avec `ctor_result = instance`.
4. À RETURN : si `ctor_result` non-nil, écrase R[0] avec l'instance (résultat = l'objet créé).

### CALL_METHOD (appel de méthode)

- Si R[cb] a une classe (instance) : garde `self` en R[cb], décale args → total = argc+1.
- Sinon (map simple/module) : décale les args depuis R[cb+2], pas de self → total = argc.

### Méta-méthodes (dispatch dans les opcodes arithmétiques)

Quand un opérande gauche est une instance, les opcodes ADD/SUB/MUL/DIV/MOD/NEGATE/EQ/LT/LE cherchent `__add`/`__sub`/... via `protoChainGet`. Si trouvé :
- Pousse un frame avec `return_dest = base+A` (registre résultat dans le frame appelant).
- À RETURN : si `return_dest >= 0`, copie R[0] du callee dans `regs[return_dest]`.

### Frame.ctor_result / Frame.return_dest

```cpp
struct Frame {
    ...
    Value ctor_result;   // non-nil = frame constructeur ; RETURN place l'instance dans R[0]
    int   return_dest = -1; // >= 0 = frame méta-méthode ; RETURN copie R[0] dans regs[return_dest]
    bool  negate_result = false; // RETURN nie (logique) R[0] avant return_dest
};
```

`negate_result` : utilisé par `<>` (via `__eq`) et par les comparaisons où
l'instance est du côté « inverse » (`a > b` avec `a` instance ⟺ `not a.__le(b)`,
`a >= b` ⟺ `not a.__lt(b)`, symétrique pour `<`/`<=`). Le résultat de la
méta-méthode est nié avant d'être écrit dans `return_dest`.

`VM::last_results_` : nombre de valeurs produites par le dernier appel/retour,
consommé par `SPREAD_RESULTS` pour mettre à `nil` les cibles d'une
destructuration multi-retour au-delà de ce que l'appel a réellement renvoyé.

## Où une erreur reçoit sa LIGNE

**Un seul endroit l'attache** : le `catch` de `run_goto`, et le **type** de l'exception dit que
c'est fait (`OllinError`, vm.h). Tout le moteur et tous les modules lèvent un message **NU**.

Avant, vingt-deux sites de `vm.cpp` collaient `err_line()` au message eux-mêmes tandis que les
builtins levaient nu, si bien que le `catch` devait DEVINER — il cherchait un motif `:<chiffre>:`
dans le texte. `assert(false, "rendez-vous a 12:30:45")` correspondait au motif : l'erreur
**perdait sa ligne**, au moment précis où elle sert (figé dans `test_errors.sh`, avec un second
cas en `3:4:5`).

**Une erreur ATTRAPÉE arrive au script telle qu'elle a été levée, sans position** : le message
est une donnée pour le programme — `assert(false, "kaboom")` s'attrape en `"kaboom"` — alors que
la position s'adresse au développeur qui lit un plantage. C'était auparavant asymétrique : les
erreurs du moteur portaient une position, celles d'un builtin non. Les deux formes sont figées
dans `tests/regressions/`.

⚠ Le type, et non le texte, est ce qui empêche une **double** position : `run_goto` est réentrant
(un rappel natif rappelle du code Ollin), donc une erreur peut traverser deux fois la boucle.

**Sondé une fois pour toutes, sur les DIX endroits où le moteur rappelle du code Ollin** :
`array.map`/`filter`/`reduce`/`sort`, `sound.generate` et les rappels de `tween` sans graphisme
(figés dans `tests/regressions/`) ; `image.mapPixel`, `ui.list` — dont les libellés appellent `__str`
dès la DÉCLARATION, et non à l'ouverture — et un `draw()` qui lève, sous Xvfb ; un
`func mouse.pressed` qui lève, au navigateur. Partout le même comportement : l'erreur est
attrapée UNE fois par le `try` englobant avec le message tel qu'il a été levé, ou signalée une
fois avec sa ligne et le programme s'arrête — au navigateur, trois clics ne produisent qu'une
erreur, la boucle s'arrêtant à la première au lieu de la répéter à chaque image.

**Un gestionnaire n'est déroulé que par la boucle qui le possède** (`handler_can_run`, vm.h) :
`run_goto` est réentrant, et un `try` ouvert SOUS le plancher de l'invocation courante
(`call_depth <= stop_depth`) appartient à une boucle englobante. La boucle imbriquée laisse alors
l'erreur traverser le cadre natif — un `throw` du script voyage dans `OllinThrow`, qui porte la
valeur. Sans cela, une erreur levée dans un rappel de `array.map` était délivrée au `catch` du
script ET s'échappait ensuite en fin de programme : la boucle imbriquée reprenait le programme
englobant à l'intérieur d'elle-même, et le cadre natif intermédiaire se réveillait avec une pile
tronquée. Même chemin pour `__str`, appelé par `print` dans une boucle imbriquée.

## Points de passage uniques de la VM

Trois questions n'ont qu'UN lieu de réponse dans `vm.cpp`, et le contourner a déjà coûté :

- **Un nom de global → son index** : `Chunk::identifier_index` (chunk.h), qui interroge la table
  déjà construite par `add_identifier`. `set_global`, `get_global` et l'initialisation d'`execute`
  parcouraient `identifiers` en comparant des chaînes — trois de ces boucles étaient IMBRIQUÉES
  (builtins, modules, membres de `core`), donc quadratiques, et `set_global` est appelé à chaque
  frame pour `deltaTime`. Un module n'est même plus CONSTRUIT si le programme ne le nomme pas.
- **Une valeur de fonction → `func_idx` + upvalues** : `resolve_func_val`, appelée par les SEPT
  sites qui en ont besoin. Le message de refus est celui de l'APPELANT, un paramètre et non un
  littéral interne : « call on non-function value » et « method call on non-function value »
  nomment deux fautes différentes pour l'auteur du script, tous deux figés par `test_errors.sh`
  et documentés par le tutoriel. C'est ce paramètre qui a permis à `CALL_METHOD` puis à `invoke_str`
  de cesser d'en garder chacun sa copie — ils en étaient les cinquième et sixième exemplaires
  écrits à la main.
  ⚠ **`invoke_str` garde sa PROPRE descente vers Ollin, et c'est mesuré, pas négligé.** La faire
  passer par `call_value_multi` — le pont unique, donc la correction évidente — coûte **+2,25 %
  d'instructions sur `fib`**, qui n'appelle jamais `__str` : `run_goto` perd un appelant direct, et
  son allocation de registres change (même mécanisme structurel que pour `SWITCH` et `LEN`). Ni
  `noinline` sur `invoke_str` ni `noinline` sur `call_value_multi` n'y changent quoi que ce soit.
  Ce qui a été gardé de la correction est la seule moitié qui ne coûte rien (+0,00 %) : la
  résolution de la valeur de fonction, qui était un `switch` écrit à la main. Ne pas refaire
  l'autre moitié.
- **Le retour d'un appel natif → Ollin** : `call_value_multi`, dont `call_value` n'est que le cas
  à un résultat. Les deux portaient les mêmes quarante lignes, donc deux endroits où le protocole
  d'appel pouvait dériver.
- **La CONVENTION D'APPEL — comment les paramètres arrivent au cadre** : énoncée en un seul
  endroit, au-dessus de `push_frame` dans `vm.h`. Neuf sites la réécrivaient, et tous répondaient
  aux mêmes trois questions dont deux seulement variaient : où NAÎT le cadre (à un registre que
  l'appelant a réservé, ou au-dessus de tout ce qu'un cadre vivant occupe), d'où viennent les
  ARGUMENTS (déjà en place ; décalés pour faire place à un `self` ; recopiés depuis l'extérieur du
  fichier de registres), et où vont les RÉSULTATS (à la base du cadre, ou à un registre nommé).
  `push_frame_copied` et `push_frame_self` nomment les deux réponses qui ne sont pas « déjà en
  place » ; le cas en place reste un appel DIRECT à `push_frame`, délibérément — c'est `CALL_FUNC`,
  `CALL_DYN` et `CALL_METHOD`, trente millions d'appels dans `bench_fib`. Coût mesuré de
  l'unification : **+0,40 % sur `fib`** (qui ne prend aucun des deux nouveaux chemins, donc
  placement), +0,00 % sur la boucle, +0,07 % sur la map — contre +1,4 % pour la tentative
  d'enveloppes annulée plus haut, dont la leçon tient toujours : nommer un axe ne doit pas ajouter
  une couche au seul chemin qui ne peut pas se le permettre.
  ⚠ `CALL_METHOD` normalise son bloc d'arguments lui-même et n'emploie donc pas
  `push_frame_self` : un builtin appelé en méthode lit ces registres-là, si bien que passer par le
  helper les décalerait deux fois.
- **`CALL_FUNC` et `CALL_DYN` ont un chemin court pour l'appel ordinaire** (fonction non variadique appelée avec exactement ses paramètres fixes) : le cadre est empilé en ligne par `push_plain_frame` (vm.h, `always_inline`, avec le test `plain_call`), sans passer par `push_frame` (ni défauts, ni zone de varargs, ni `ClosureRef` par valeur, ni prologue). `CALL_DYN` ne construit une `ClosureRef` que si la fermeture a capturé quelque chose. Mesuré en instructions exécutées (`icount.sh` et les huit autres scripts de `bench/`, contre le moteur d'avant) : `fib` −18,7 %, `calls` −20,3 %, `closures` −9,6 %, tous les autres à ±0,3 %. Mesuré en temps : `fib` environ −10 à −15 %. `CALL_METHOD` passe encore par `push_frame`, qui reste le chemin des appels variadiques, à arguments par défaut ou de classe. La fonction partagée garde les deux chemins d'accord, mais les champs du cadre posés dans `push_plain_frame` doivent suivre ceux de `push_frame`.
- **Les varargs sont SOUS le cadre, comme en Lua** (`push_frame`) : un appel variadique qui reçoit des arguments en trop
  les laisse là où l'appelant les a posés, et son cadre part au-dessus de TOUS ses arguments, ses paramètres fixes y étant
  recopiés. Aucun cadre vivant n'écrit sous sa propre base, donc les varargs ne bougent jamais. Ils étaient rangés AU-DESSUS
  de la fenêtre, où la fenêtre de chaque appelé pouvait les atteindre : il fallait les relever devant chaque nouveau cadre
  (`lift_varargs_above`, un repère `va_low_` pour ne pas marcher la pile à chaque appel, et quatre appelants), et un relèvement
  oublié ou limité à l'appelant immédiat a enterré deux fois des varargs (`vaThreeDeep` dans `tests/regressions/`). Les
  résultats d'un tel cadre retournent à la base de l'appel (`Frame::result_base`) : le compilateur fait passer chaque retour
  d'une fonction variadique par `RETURN_V` avec `C = 1` (`emit_return`), si bien qu'`op_RETURN`, le chemin de `fib`, n'a rien
  à tester ; `RETURN_V` passe alors les registres eux-mêmes à `finish_return`, sans tampon (le déplacement va vers le bas).
  Mesuré : −16 % d'instructions sur un programme d'appels variadiques, les repères à ±0,4 % ; un retour d'une fonction
  variadique appelée SANS argument en trop paie 58 instructions de plus (l'appel hors ligne). ⚠ Recaler la base puis sauter
  dans `op_RETURN` supprimait ce surcoût mais coûtait deux instructions par tour à `loop` (allocation de registres de
  `run_goto`). ⚠ Chaque cadre variadique occupe `n_fixed` registres de plus (ses paramètres recopiés) : une récursion
  variadique à quatre paramètres fixes atteint le plafond de registres à 408 niveaux au lieu de 681, comme en Lua.
- **Le fichier de registres ne se réalloue JAMAIS** : `execute` en réserve la capacité entière (`k_max_regs`) et
  `grow_regs` refuse d'aller au-delà. Le plafond est de **1 048 576 cases en natif** (16 Mo d'espace d'adresses : le système
  ne donne une page qu'à son premier usage, la mémoire résidente d'un programme ordinaire est inchangée, mesuré) et de
  **65 536 en WASM**, où la mémoire linéaire est engagée dès l'allocation (1 Mo). Il était de 4 096 pour tout le
  programme : une fonction récursive de trois registres échouait vers 1 300 niveaux. C'est ce qui permet à `run_goto` de tenir `R`, un pointeur sur la fenêtre du cadre
  (`R0 + base`), recalculé par `SET_BASE` à chaque changement de `base` et nulle part ailleurs. Tout nouveau site qui
  fait CROÎTRE `regs` passe par `grow_regs`, jamais par `regs.resize` : rétrécir est sûr, grandir hors de la capacité
  déplacerait le tampon et laisserait `R` pendant. Mesuré : `loop` −13 %, `float` −8 %, `array` −10 % d'instructions.

**`RetBuf` sert à TOUT tampon d'appel, pas seulement aux retours** : un appel natif vers un builtin
en avait un `std::vector`, donc une allocation et une libération **par appel**, sur deux chemins qui
sont des boucles — `arr.map(math.floor)` en fait un par élément, et `Color(r, g, b)` dans un `draw`
un par couleur (une classe native a un `init` builtin). Mesuré : **−10,4 %** sur `map` d'un builtin
appliqué à 200 000 éléments, **−5,3 %** sur 300 000 `Color`, et **+0,00 %** sur les trois repères.

**La TAILLE d'un cadre est décidée par `push_frame` seul.** `push_frame_copied` et
`push_frame_self` lisaient `reg_count` pour dimensionner d'avance, donc la même règle vivait à
trois endroits qui devaient s'accorder à la main ; elles ne grandissent plus le fichier de
registres que pour les cases qu'elles ÉCRIVENT elles-mêmes. Neutre à l'instruction près.

**La copie d'une `Value` (`operator=(const Value&)`) est forcée EN LIGNE, `retain()` NE l'est PAS** (value.h). GCC sortait les
deux de `run_goto`, si bien que chaque copie d'un objet compté payait deux appels. Mesuré (`opcost.sh`, instructions par
opération) : copie seule en ligne, lecture d'upvalue et de globale −14, appel de fonction −13, comparaison et saut −14, appel
de méthode −17, création d'instance −30 ; `map` −0,95 %, `entities` −1,01 %, mais `loop` **+1,33 %** et `fib` +0,19 % :
l'addition y perd UNE instruction par l'allocation de registres de `run_goto`, son corps étant inchangé. ⚠ Mettre aussi
`retain()` en ligne a été essayé puis RETIRÉ : avec lui seul, `map` +1,21 % et `entities` +1,47 % ; avec les deux,
`map` +1,75 %.

**Les valeurs d'un retour multiple sont rassemblées sur la PILE** (`RetBuf`, vm.h) jusqu'à huit,
avec repli sur un vecteur au-delà : un `std::vector` par retour, c'était une allocation et une
libération pour ce qui est presque toujours une ou deux valeurs. Mesuré sur 300 000 tours faisant
un retour à deux valeurs et un retour variadique : **−10,3 %** (453,9 M → 407,1 M d'instructions).
`op_RETURN`, le chemin chaud, n'a jamais eu de vecteur.

Et **la queue d'un retour** vit dans `finish_return` (`noinline`, comme `nil_result_slot`),
partagée par `RETURN_V` et `RETURN_SPREAD` qui en portaient chacun leur copie. `op_RETURN` garde
sa version courte : c'est le chemin chaud, mesuré, et il n'a pas besoin du vecteur intermédiaire.

**Les TROIS opcodes d'appel par valeur partagent un seul corps** (`call_dyn_common`) : `CALL_DYN`,
`CALL_VA` (une queue multi-valeurs déjà matérialisée) et `CALL_VARARGS` (une queue `...`). Leur
seule différence est le NOMBRE d'arguments que porte le bloc ; tout l'arbre builtin / classe /
fonction est écrit une fois.

⚠ **Une queue `...` s'écrit à la suite des arguments fixes, pas dans une zone neuve.** `CALL_VARARGS`
avait son propre mécanisme : recopier les arguments fixes et les varargs dans une zone fraîche
au-dessus de tout, appeler là-haut, redescendre les résultats. Il fallait la dimensionner sur deux
besoins à la fois (les arguments ET les slots de résultat d'un builtin). Les varargs de l'appelant
étant sous son cadre, `append_caller_varargs` les recopie simplement à la suite des arguments fixes,
puis l'appel se fait comme n'importe quel autre.

⚠ **Un `Frame` se construit EN PLACE** (`call_stack.emplace_back()` puis remplissage de
`back()`) : le remplir en local puis le pousser était un déplacement complet de la structure et de
son vecteur d'upvalues à **chaque appel** — trente millions de fois dans `bench_fib`. Et les
champs du frame se lisent **une fois** dans une référence (`const Frame& fr`) : cinq
`call_stack.back()` entrelacés avec des écritures dans `regs` font recharger le pointeur du
vecteur, les deux vecteurs étant indiscernables pour le compilateur.

## Builtins : convention de retour (modèle Lua)

Signature : `using BuiltinFn = int (*)(CallCtx&)`. Comme une `lua_CFunction`, un
builtin **écrit ses valeurs de retour dans les slots résultat** puis **renvoie
leur nombre** (repris dans `last_results_`). Les slots résultat sont
`ctx.args[0..]`, c'est-à-dire les registres à partir du call_base — là où
`RETURN_V` place déjà les retours d'une fonction du langage. Un builtin écrase
donc ses propres arguments (déjà lus), exactement comme `RETURN_V`.

- `ctx.ret(v)` : écrit `v` dans le slot 0 et renvoie 1 (cas courant : une valeur).
- `ctx.setResult(i, v)` : écrit la i-ème valeur (suivi de `return n;`).
- `ctx.result_cap` : nombre de slots **sûrs** (= `reg_count` du frame − A). Toute
  écriture est bornée à cette capacité → aucun débordement hors du frame.

**Invariant registre (sûreté mémoire)** : chaque frame pose
`regs_end = reg_base + reg_count` et `regs` est dimensionné à
`≥ reg_base + reg_count` ; d'où `result_cap = frame.regs_end − reg_base − A`.
Le compilateur force `reg_count ≥ call_base + n` pour une destructuration à `n`
cibles (compiler.cpp), donc `result_cap ≥ n` : un builtin peut toujours remplir
les cibles, et les valeurs excédentaires tombent dans les temporaires du frame
(ignorées, jamais au-delà de `regs_end`). **Le frame top-level doit initialiser
`regs_end = top_reg_count`** (sinon `result_cap ≤ 0` et `ctx.ret` n'écrit rien).

Les 6 sites d'appel builtin (vm.cpp : `CALL_DYN`, `CALL_METHOD`, `invokeStr`,
init ctor, hook `run`, `callValue`) fixent `result_cap` puis `last_results_ = fn(ctx)`.

**Sens inverse (natif→Ollin), multi-retour** : `VM::callValue` (utilisé par les
builtins d'ordre supérieur — `array.map/filter/reduce`, `mouse`/`keyboard`, …)
rappelle une fonction Ollin mais ne renvoie qu'**une** valeur (`regs[call_base]`).
Pour récupérer plusieurs retours (ex. `image.mapPixel` dont le callback renvoie
`r,g,b,a`), utiliser `VM::callValueMulti(fn, args, argc, out, out_cap) → n` : après
`runGoto`, les valeurs de retour sont déjà en `regs[call_base..]` et `last_results_`
en donne le compte ; la méthode en recopie `min(last_results_, out_cap)` dans `out`
avant de rétrécir `regs`. Aucun mécanisme moteur nouveau — seulement la lecture des
valeurs déjà produites.
