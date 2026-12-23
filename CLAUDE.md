# Ollin — langage de script
> Minimaliste · expressif · dynamiquement typé · compilé en bytecode · embarquable

Le dépôt contient trois choses : le **moteur** (C++17, `src/`), l'**application web** servie par GitHub Pages
(`docs/` : playground, tutoriel, exemples, le moteur compilé en WASM) et la **suite de tests** (`tests/`).
La référence de la syntaxe et de la sémantique est `docs/grammar.ebnf` ; celle de l'API, `docs/views/tutorial.html`.
Le fonctionnement interne est commenté **dans le code** : ce fichier ne porte que ce que le code ne dit pas.

## Règles de travail

**Réponses.** Toujours en français, en phrases complètes, simples et courtes. Pas de style télégraphique, pas de JSON
brut, pas d'anglicismes fabriqués ni de jargon maison.

**Périmètre.** Ne faire que ce qui est demandé. Si deux lectures raisonnables divergent, poser UNE question brève avant
de coder ; sinon agir sans demander confirmation.

- **Un plan n'autorise pas à coder** : attendre un GO explicite. Répondre à une question de cadrage n'est pas un GO.
- **« next »** demande UNE proposition, avec ses options, puis d'attendre le choix.
- **Une revue se corrige** dans le même tour, sans demander. Seule exception, dite en une ligne : une correction qui
  changerait un comportement voulu ou déborderait largement du périmètre.
- **`todo.md` appartient à l'utilisateur** : ne pas le lire pour y chercher du travail, ni l'éditer, ni proposer son contenu.
- **DRY** : chercher l'existant avant d'écrire. Trois lignes présentes à deux endroits deviennent une fonction ; ce que
  tous les exemples refont à la main revient au moteur.

**Langue du dépôt : l'anglais**, partout — identifiants, commentaires, messages d'erreur, interface, tutoriel, scripts.
Deux exceptions arrêtées, à ne pas rediscuter : ce fichier et `.claude/` sont en français ; les **données d'une
fonctionnalité multilingue** (`docs/samples/*/texts.ol`, noms de jours et de mois de `date`) sont dans leur langue. Les
jeux traduits ont le français par défaut et l'anglais en second. Pour contrôler, passer chaque mot à `aspell` : refusé en
anglais et accepté en français, c'est un oubli. Les accents des tests UTF-8 et des plages Latin-1 sont des données.

**Git.** Tout va sur **`main`** : un commit par fonctionnalité complète, poussé aussitôt sur `origin/main`, même quand
l'outillage impose une autre branche. **Jamais de `Co-Authored-By` ni de mention de Claude** dans l'historique.
`bash tests/run.sh` passe avant CHAQUE commit, y compris pour un commentaire ; le hook `tools/git-hooks/pre-commit`
recompile et l'impose.

**Écrire du code Ollin.** Avant tout fichier `.ol`, lire `docs/grammar.ebnf` puis `tests/syntax.ol` ; essayer ensuite avec
`./build/ollin <script>` avant tout build WASM.

**Commentaires** (C++ et Ollin). Seulement le *pourquoi* : invariant, piège, décision, ordre requis. Jamais le *quoi*, ni
l'historique, ni de séparateur décoratif. L'en-tête d'un exemple tient en une phrase, plus l'idée qui le distingue ;
`description` et `controls` vont dans `docs/samples/index.json`, les longs récits dans un `README.md` du dossier.

## Commandes

| But | Commande |
|---|---|
| Compiler | `cmake --build build -j4 --target ollin` |
| Toute la suite (quelques secondes) | `bash tests/run.sh` |
| Tests des exemples | `bash tests/samples.sh` (`--affected` : ceux que le changement touche) |
| Lire le bytecode | `./build/ollin --dump <script>` |
| WASM | `source /root/emsdk/emsdk_env.sh && bash tools/build-wasm.sh`, puis committer `docs/wasm/` |
| Moteur avec raylib, puis lancer sous Xvfb | `bash tools/native-gfx.sh` puis `bash tools/run-headless.sh <script.ol>` |
| Coût d'un changement de la VM | `bash bench/icount.sh [réf] [réf]`, `bash bench/opcost.sh [réf] [réf]` |
| Skills | `/perf`, `/cover`, `/code-review`, `/simplify`, `/audit` |

## Architecture

```
source .ol → Lexer (token.h) → Parser (ast.h) → Compiler (chunk.h) → VM à registres
```

Chaque étage ne connaît que les types qu'il consomme et produit. Compilateurs : **GCC et Clang** (le *computed goto*
exclut MSVC) ; le WASM passe par Clang et exécute la même VM. Cibles : Windows, Linux, macOS, iOS, Android, WASM.

| Où | Quoi |
|---|---|
| `src/opcode.h` | format d'instruction 64 bits et liste UNIQUE des opcodes (`OLLIN_OPCODES`) |
| `src/value.h`, `closure.h`, `coroutine.*`, `collections/` | valeurs de 16 octets, comptage de références, pools |
| `src/compiler.*`, `scope_tables.h` | portées, registres, inlining, table de `switch` |
| `src/vm.*` | `run_goto`, convention d'appel (`push_frame`), cache de `GET_INDEX` |
| `src/paths.*` | la seule règle de résolution d'un chemin (imports, ressources) |
| `src/modules/` | modules natifs ; ceux qui exigent un écran ont un `*_stub.cpp`. `graphics_*` = module `gfx` |
| `src/shaders/` | GLSL embarqué à la configuration CMake |
| `docs/app.js`, `docs/views/`, `docs/lib/` | routeur, vues (`init(ctx)` → `cleanup()`), modules partagés |
| `docs/samples/` | exemples ; `index.json` est le catalogue, `lib/` les bibliothèques partagées |
| `tools/` | outillage ; l'en-tête de chaque script dit son usage |

**Le langage en bref** : `var` est local, `global` déclare une globale, tout nom doit être déclaré ; les tableaux sont
indexés à partir de 1 ; `0`, `nil`, `false` et le vide sont FAUX ; un booléen ne se mêle pas aux nombres ; `/` rend un
flottant ; les imports sont aplatis dans le programme.
**Globales du moteur** : `deltaTime`, `elapsedTime`, `W`, `H`, `CX`, `CY`, `SIZE`. Animer avec `elapsedTime`, pas `time()`.
**Points d'entrée** : `setup()`, `update()`, `draw()` ; un `draw()` sans `gfx.canvas` crée le canvas APRÈS `setup()`.

## Conventions de nommage

| Surface | Convention |
|---|---|
| API Ollin, fonctions | `camelCase` (`setPos`), jamais de `_` ; méta-méthodes `__add` exemptées |
| API Ollin, classes | `PascalCase` (`Color`, `Camera`) |
| C++ interne | `snake_case`, statiques de fichier `s_…`, types en `PascalCase` |
| Identifiants externes (raylib, `emscripten::val`, JavaScript d'un `EM_ASM`, GLSL) | conservés tels quels |

`tests/check_naming.sh` vérifie les deux sens. Le module graphique s'appelle `gfx`, sans alias. **Un renommage d'API n'a
ni alias ni migration automatique** : corriger dans le même commit les exemples du dépôt, puis les projets de
`ludowik/ollin-projects` (à rattacher par `add_repo`) en LANÇANT chacun. Un rappel renommé ne plante pas, il n'est
simplement plus appelé.

**Style C++** : `.clang-format` fait autorité (4 espaces, 120 colonnes, K&R). En plus : une instruction par ligne, jamais
de corps de fonction sur la ligne de sa signature, `visit()` compris.

## Tests

| Fichier | Rôle |
|---|---|
| `tests/syntax.ol` | la **forme** : toute construction du langage, étiquetée `## [grammar: règle]` |
| `tests/regressions/{language,modules}/` | le **comportement** : un fichier par domaine |
| `tests/test_errors.sh` | l'**échec** : ce qui est refusé, et avec quel message |
| `tests/check_*.sh`, `tests/unit/` | les gardes et les tests unitaires C++ ; leur en-tête dit ce qu'ils protègent |
| `tests/gfx_*_test.ol` | ce qui exige raylib, sous Xvfb |
| `docs/samples/**/<nom>_test.ol` | la logique d'un exemple, à côté de lui |

- **Une évolution de la syntaxe** met à jour ensemble `grammar.ebnf`, `syntax.ol`, le tutoriel et `tools/ollin-vscode/`.
- **Un test vaut par sa mutation** : casser la ligne et voir le test échouer. Une ligne exécutée n'est pas une ligne vérifiée.
- **Un exemple nouveau** s'ajoute à `index.json` (`group`, `description`, et `controls` s'il prend des entrées).
  Sa vignette vient de `tools/gen_sample_icons.js`, à lancer à la main.

### Tests graphiques

Les deux chaînes FONCTIONNENT dans le conteneur : un échec est un détail à corriger, pas une impossibilité.

- **Xvfb, à préférer.** `./build/ollin` n'a pas de graphisme (`gfx` y est nil) : utiliser `build-gfx/ollin`, construit en
  tâche de fond au démarrage de la session. Le script capture par `gfx.screenshot("f.png")` (chemin relatif, écrit en fin
  d'image) et doit finir par `gfx.quit()`.
- **Navigateur.** `NODE_PATH=$(npm root -g) node script.js`, avec un serveur HTTP node DANS le script
  (`tools/serve-docs.js`) ; un serveur en arrière-plan fait échouer la commande. Options de Chromium : `--use-gl=angle
  --use-angle=swiftshader --no-sandbox`. Un toucher ou un clic doit durer 150 ms, sinon le moteur ne le voit pas. Pour le
  son, ajouter `--autoplay-policy=document-user-activation-required`. Tester la densité avec `deviceScaleFactor` 2 et 3.
- **Un appareil hors d'atteinte (iPhone) ne se devine pas** : faire afficher ses mesures par l'application (`#/perf`,
  section « This window » ; `keyboard.trace`) et les demander à l'utilisateur. Dire ce qui n'est pas vérifié.

## Performance

- **Mesurer avant d'affirmer, et n'inventer aucune cause.** Tous les gestionnaires vivent dans une seule fonction : le temps
  bouge de ±7 % par simple déplacement du code. `icount.sh` tranche : instructions en hausse = coût réel ; stables = placement.
- **Un opcode, un argument ou une enveloppe de plus sur le chemin chaud coûte à TOUS les programmes**, par l'allocation de
  registres de `run_goto`. Préférer un champ libre d'un opcode existant, et mesurer `loop` et `fib`, même sans rapport.
- **Comparer** en tourniquet (minimum par binaire), même machine, même série, même `CMAKE_BUILD_TYPE`, même compilateur
  (GCC devance Clang de 20 à 25 % sur les appels). Jamais d'une machine ou d'une session à l'autre.
- **Les scripts de `bench/` ne changent pas** : l'historique en dépend. Les temps presque nuls de LuaJIT et de Java sur
  `objects`, `classes` et `closures` sont réels (objets éliminés par le JIT).

**Essayé, mesuré, retiré — ne pas refaire sans idée neuve :**
- cache de `GET_INDEX` sur la chaîne de classes sans les formes ; cache d'écriture par forme dans `SET_INDEX` ;
- `always_inline` sur `Array::set` ou sur `Value::retain` ; `is_instance` et `has_class_link` fusionnées ;
- upvalue par pointeur de case à la Lua ; `ip` en variable locale ; troisième locale pour `ch->funcs` ;
- `invoke_str` passant par `call_value_multi` ; enveloppes nommées autour de `push_frame` ; chemin court dans `CALL_METHOD` ;
- `MOD`/`MODK` en deux instanciations de macro, comme les autres opérateurs ; dépilage des `try` par la VM au `RETURN` ;
- `yield` par exception C++ ; suppression du `CLEAR_REGS` final d'une fonction ; retrait de `Iterator::primary_is_val` ;
- cofacteurs au lieu de l'inverse dans `lit.vert` ; relief par attributs d'instance (`gfx.heightfield` le remplace).

## Pièges

Chacun a coûté un bug réel. `/code-review` vérifie cette liste.

### Moteur
- **Computed goto** : une variable à destructeur non trivial (`Value`, `std::vector`…) vit dans un bloc `{}` fermé AVANT `NEXT()`.
- **Type nouveau** : ref-compté APRÈS le pivot `T_STRING`, sinon avant. Jamais de constructeur `Value(bool)`.
- **Pools** : `release()` vide l'objet AVANT de tester la capacité (ré-entrance). Un accesseur de pool est une variable
  `inline` d'espace de noms, jamais une statique de fonction.
- **Fichier de registres** : il ne se réalloue jamais ; grandir passe par `grow_regs`. Un builtin écrit ses résultats
  dans `args[0..]`, au plus `result_cap` : lire ses arguments d'abord, et copier un objet avant de rendre ce qu'il tient.
- **Registres du compilateur** : passer par `alloc_reg` et `reserve_regs_to`. `fn_stack_` reste un `std::deque`.
- **Tout chemin qui quitte un corps** (`break`, `continue`, `return`, `throw`) ferme ses upvalues et dépile ses `try`,
  ceux d'un `return` APRÈS l'évaluation des valeurs.
- **Nœud d'AST nouveau** : répondre à `exported_names`, `for_each_body`, `for_each_expr`/`for_each_child`,
  `variable_name` et `written_names`. Un oubli sur ceux qui ont un défaut est silencieux.
- **État d'exécution ajouté à la VM** : l'ajouter aussi à `CoState` et à `swap_exec_state`.
- **Appeler du code Ollin** (rappel, `__str`, setter) peut déplacer ou détruire ce qu'on tient : identités `{slot, gen}`,
  aucune référence gardée à travers l'appel, arguments copiés avant.
- **Erreurs** : lever un message NU ; `run_goto` seul y attache la ligne.
- **Argument texte** : `gfx.text` et `measureText` convertissent toute valeur ; partout ailleurs, refuser ce qui n'est
  pas une chaîne. Ne jamais remplacer en silence par un défaut.
- **Outillage** : une donnée que la VM ne lit pas reste hors de `Chunk`.

### Modules et rendu
- **État d'un programme** : il se remet à zéro au DÉMARRAGE (`ollin_run`, `gfx_program_reset`), ni dans `gfx.run` ni dans
  `gfx.canvas`, qui arrivent après les déclarations du script.
- **Audio** : aucun code Ollin, allocation ni verrou dans le rappel audio. Un contexte suspendu ne reprend que depuis le geste.
- **Tactile** : un identifiant de contact peut valoir 0. Le navigateur prouve un LEVER, il n'autorise pas une pose. Un
  pincement émule aussi la souris.
- **Capture et lecture de pixels** : vider d'abord le lot rlgl, lire à la taille PHYSIQUE, et rendre la cible de l'image
  courante (`BeginTextureMode` ne s'imbrique pas).
- **Texte** : toujours par `engine_draw_text`, jamais `DrawTextEx` (les polices sont des champs de distance).
- **Texture peinte par rendu** : ses lignes sont inversées (`gpu_flipped`) ; toute écriture CPU passe par `upload_cpu`.
- **Densité** : la cible de rendu a toujours la densité de l'écran, sans suréchantillonnage.
- **Interruption de la boucle** : elle se DÉCLARE (`gfx_clock_break`, `resumeLoop` côté web), sinon les animations sautent.
- **3D** : un maillage a 65 535 sommets au plus. Opaque d'abord, transparent ensuite.
- **`EM_ASM`** est une macro : pas de virgule hors parenthèses (ni littéral de tableau ou d'objet, ni `var a, b`).
- **Consoles Linux (GLES)** : `GLES=1 bash tools/native-gfx.sh` ; lier avec `-static-libstdc++ -static-libgcc`.

### Application web
- **`cleanup()`** retire tout écouteur global et met la boucle en pause.
- **Les modules de `docs/lib/` ne s'importent jamais statiquement entre eux** : `import('…?v=' + version)`, contre le cache.
- **État global de la page** (manifeste, titre, icône) : le défaire si la vue est remplacée pendant son démarrage.
- **Vues** : leurs particularités se déclarent dans `ROUTES` (`app.js`), jamais par un nom de vue testé en dur.
- **Lancer un programme** vide d'abord le moteur (`loadProjectIntoRuntime`), sinon il voit les fichiers du précédent.
- **Chemins** : `resolveImport` et `pathNormalise` (`pg-run.js`) suivent la règle de `src/paths.h`. Une ressource se
  cherche à côté du programme ; au navigateur, elle doit être nommée en toutes lettres dans le code.
- **GitHub** : toute écriture passe par `commitOnBranch`, qui se rejoue si la branche a bougé. Un fichier est une source
  ou une ressource selon son RÔLE, pas selon son extension.
- **iOS** : `focus()` n'ouvre le clavier que dans le geste (`touchend`). Après une rotation, la page reste défilée
  (`keepPageAtTop`). La place de la barre de titre de Safari sur Mac se mesure par `outerHeight − innerHeight`.
- **Contraste, à calculer (WCAG)** : texte ≥ 7:1, texte atténué et boutons ≥ 4,5:1, contour interactif ≥ 3:1.
  `--border` décore, `--border-strong` identifie un contrôle.

### Code Ollin
- Un identifiant, un indice ou un compte qui peut valoir 0 se compare à `nil`, jamais par véracité.
- Un champ animé par `tween` est flottant entre ses bornes : l'arrondir avant de s'en servir d'indice.
- Un son demandé dans `setup()` ne s'entend pas : le navigateur attend un geste.
- Un rappel d'entrée déclaré deux fois : le dernier l'emporte en silence. Les garder dans le fichier d'entrée. Même effet
  pour deux fonctions de même nom dans des fichiers importés.

## Décisions de l'utilisateur

À ne pas rouvrir :
- **Accueil** : une tuile LANCE le programme ; un nouveau lancement rouvre la dernière vue visitée.
- **Kiosque (`#/play`)** : exemples du dépôt seulement ; quitter le plein écran met en pause et ramène à l'écran de lancement.
- **Zone d'affichage** : donnée en entier, sans marge pour l'encoche ; le programme lit `window.safeTop`, `safeBottom`…
- **Orientation** : celle du départ est gardée, sauf `gfx.fitArea()` ; le canvas n'est jamais tourné.
- **Vignette d'un projet** : prise quoi que montre l'image, puis conservée ; seul « Capture » la remplace.
- **Supprimer un projet** supprime aussi sa copie GitHub, par défaut.
- **`gfx.stats`** : n'apparaît que si le débit tombe 5 % sous celui de l'écran ou si la mémoire croît de moitié.
- **`ui`** est indépendante du viewport ; une valeur saisie n'est écrite qu'à la validation.
- **`tween`** n'arrondit jamais. **`gfx.noLoop()`** ne suspend que `draw()`. Les rappels de `mouse` ne sont pas filtrés au toucher.
- **`https`** : navigateur d'abord, le natif répond `"unsupported"`. **`file.read`** n'a pas de plafond de taille.
- **Émulateurs** : choisir un programme reprend sa dernière sauvegarde.
- **Contenus empruntés** : un script de `tools/` rejoue la provenance et porte la licence. `dragon.glb` et `helmet.glb`
  interdisent l'usage commercial ; les ROMs et les images de `frog` sont gardées pour l'usage personnel de l'utilisateur.

## Entretien de ce fichier

Une ligne n'entre ici que si, sans elle, une session future prendrait une mauvaise décision : une règle, une décision de
l'utilisateur, un piège invisible, un résultat négatif. **Une à trois lignes par entrée.** L'explication va en commentaire
à côté du code, la mesure dans le message de commit, le détail d'un exemple dans son dossier. Retirer ce qui est périmé.
La version longue d'avant le 23/12/2026, avec ses mesures, se lit par `git show a39ef32f:CLAUDE.md`.
