---
name: perf
description: Relevé de performances complet — temps (bench/bench_all.sh) ET travail (bench/icount.sh), publiés dans la vue #/perf. Se lance sans argument ; RUNS=N pour changer le nombre d'exécutions.
---

`temps + instructions → publication dans #/perf → commit`

Se lance aussi quand l'utilisateur dit simplement « perf ». Ce fichier est la référence du relevé.

## Phase 1 — le TEMPS

`RAW=1 bash bench/bench_all.sh` (ou `RUNS=5 RAW=1 …` si l'utilisateur donne un nombre).

**`RAW=1` dès le PREMIER passage**, jamais un second : le tableau n'affiche que des multiples,
alors que le fichier publié stocke des temps, et `RAW=1` ajoute une ligne
`RAW <id> <lua> <ollin> <python>` en secondes par benchmark. Relancer le banc pour obtenir ces
temps donne un DEUXIÈME relevé, qui diffère du premier par le bruit — le rapport et le fichier
publié cessent alors de s'accorder (constaté).

Ce que le script fait déjà, et qu'il ne faut pas refaire à la main : il localise seul les
interpréteurs, lance chaque benchmark **RUNS fois** (3 par défaut) et garde le **meilleur** temps,
mesure le temps **PROCESSEUR**, lu par le script lui-même (donc hors démarrage), dans les cinq langages, et affiche une somme de contrôle par
benchmark. Une colonne à `N/A` signifie qu'un interpréteur manque — le dire, ne pas le contourner.
Si `lua5.4` manque, `sudo apt-get install -y lua5.4` suffit ; **ne jamais compiler Lua depuis les
sources** (`lua.org` est bloqué par le proxy).

## Phase 2 — le TRAVAIL

`bash bench/icount.sh` — compte d'instructions exécutées (callgrind), déterministe et indifférent
à l'adresse du code comme au cache. C'est la seule mesure qui distingue un coût réel d'un effet de
disposition.

## Phase 3 — publier

Deux fichiers, deux natures opposées, ne pas les confondre :

- **`docs/data/bench-snapshot.json` est REMPLACÉ**, jamais complété. Un temps ne vaut que pour une
  machine et un moment, donc une série historique de temps n'aurait aucun sens. Le fichier porte
  `date`, `commit`, `runs`, `machine`, `build` — un relevé sans son contexte serait trompeur —
  puis la référence Lua et les concurrents. Relever le contexte pour de vrai :
  `git rev-parse --short HEAD`, `date -I`, `lscpu | grep -E "Model name|^CPU\(s\)"`,
  `g++ --version`. Garder le champ `_` d'en-tête, qui explique le fichier à qui l'ouvre.
  ⚠ Les champs `ollin` et `python` sont des **temps en secondes**, comme `lua` : c'est la vue qui
  en dérive le multiple. Y ranger un multiple ferait afficher n'importe quoi (la vue a longtemps
  lu le temps comme un multiple, et annonçait Ollin seize fois plus rapide que Lua sur la boucle).
  `benchmarks` a une entrée par benchmark de `bench_all.sh` : un benchmark nouveau y reçoit son
  `id`, son `name` et une phrase `what` qui dit ce qu'il exerce.
  ⚠ Écrire le JSON en gardant l'indentation du fichier (2 espaces) : le réécrire avec un autre
  format rend un diff de plusieurs centaines de lignes pour trois chiffres changés.
- **`docs/data/icount-history.json` s'ALLONGE** : ajouter un jalon à `milestones`. Garder le
  champ `_`, `tool`, `machine` et `scripts` tels quels.
  ⚠ **Vérifier d'abord qu'il ne MANQUE pas de jalon** : la série veut une entrée par journée où le
  moteur a été touché, et elle s'était laissée distancer de huit journées. Les journées attendues
  sortent de `git log --format="%ad %h %s" --date=short -- src/vm.cpp src/value.h src/compiler.cpp
  src/opcode.h src/vm.h src/collections/` (le conteneur part d'un clone superficiel :
  `git fetch --unshallow origin` d'abord). Rattraper avec `bash bench/icount.sh <réf> <réf>`, qui
  construit chaque commit dans une copie jetable — le jalon d'une journée est son DERNIER commit
  moteur.
  ⚠ Et **calibrer avant de mêler des mesures de sessions différentes** : remesurer le dernier
  jalon déjà enregistré et comparer à sa valeur stockée. Mesuré le 04/09 sur `f18b220` : écart de
  **0,02 %** (fib +8 799 sur 97,8 M), donc la série est comparable d'une session à l'autre. Sans
  cette calibration, un écart de bibliothèque C ou de version de compilateur passerait pour un
  changement du moteur.

  ⚠ **Un jalon par JOURNÉE cumule tous ses commits** : le sujet affiché, celui du dernier, n'en porte ni le mérite ni le
  blâme. Attribuer un écart à un commit demande de mesurer CE commit.
  ⚠ **Une série nouvelle se remplit sur tout le passé** : la vue exige que chaque jalon porte toutes les séries, donc
  le script doit tourner sur le plus ancien moteur de la série, celui du 20/06/2026 (avant, le langage ne suffit pas).

La vue `#/perf` lit les deux et reste valide si l'un manque (sa section disparaît).

## Phase 4 — rendre compte, puis committer

Un rapport en **texte lisible** — jamais un dump de JSON (règle projet). Y faire figurer, sans
qu'on ait à le demander :

- le tableau des temps, avec le temps absolu Lua comme référence et les coefficients ;
- les comptes d'instructions de `fib`, `loop`, `map` et `entities` ;
- **la limite de validité** : ces chiffres ne valent que pour cette machine et ce moment, et ne se
  comparent ni à une autre machine ni à une autre session.

Puis `bash tests/run.sh`, commit, push (`main` et la branche de session).

## Ce qui est PROSCRIT dans le rapport

- Inventer une raison à un écart. S'en tenir aux faits mesurés.
- Attribuer un écart de quelques pour cent à un changement de code sans l'avoir mesuré : la
  disposition du code fait ±7 % sur `fib` (fait vérifié). Instructions stables et
  temps qui bouge ⇒ placement, il n'y a rien à optimiser.
- Comparer à des chiffres d'une autre session ou d'une autre machine, même « pour donner une
  idée ».
- Présenter une dérive mesurée sur des commits qui ne touchent pas le moteur : les bons jalons
  sortent de `git log -- src/vm.cpp src/value.h src/compiler.cpp src/opcode.h src/vm.h
  src/collections/`. Le conteneur part d'un clone superficiel, donc `git fetch --unshallow origin`
  avant toute mesure d'histoire.
