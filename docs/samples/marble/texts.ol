## The texts of the marble, in French (the default) and English. The French strings are the translation the game asks for, not a slip in the language of the repository.

import "../lib/i18n.ol"
import "../lib/menutexts.ol"

const TEXTS = {
    fr: {
        title: "La bille",
        total: func(stars, most) return "{stars} étoiles sur {most}" end,
        level: func(number, name) return "{number}. {name}" end,
        goals: func(gold, silver) return "3 étoiles : {gold} s    2 étoiles : {silver} s" end,
        best: func(time) return "Record : {time}" end,
        noBest: "Pas encore de record",
        locked: "Finissez d'abord le niveau précédent",
        finger: "Au doigt",
        phone: "En inclinant",
        noSensor: "Cet appareil n'a pas de capteur : jouez au doigt",
        denied: "Capteurs refusés : jouez au doigt",
        play: "Jouer",
        paused: "Pause",
        resume: "Continuer",
        again: "Recommencer",
        levels: "Niveaux",
        next: "Niveau suivant",
        won: "Arrivée !",
        record: "Nouveau record !",
        time: func(time) return "Temps : {time}" end,
        howTo: "Comment jouer",
        help: [
            "Faites rouler la bille jusqu'à l'anneau doré, sans tomber. Si elle tombe, elle repart du dernier anneau bleu touché, et le chrono continue.",
            "Au doigt : posez-le n'importe où et glissez dans la direction voulue. Plus il s'éloigne, plus le monde penche.",
            "En inclinant : la position du téléphone au départ est le niveau zéro. Pour la reprendre, mettez en pause puis continuez.",
            "Au clavier : les flèches penchent le monde, P met en pause, R recommence.",
            "Les plaques orange font sauter, les brunes s'écroulent peu après avoir été touchées. Le temps décide du nombre d'étoiles."
        ]
    },
    en: {
        title: "The marble",
        total: func(stars, most) return "{stars} stars out of {most}" end,
        level: func(number, name) return "{number}. {name}" end,
        goals: func(gold, silver) return "3 stars: {gold} s    2 stars: {silver} s" end,
        best: func(time) return "Best: {time}" end,
        noBest: "No best time yet",
        locked: "Finish the level before it first",
        finger: "Finger",
        phone: "Tilt",
        noSensor: "This device has no sensor: play with a finger",
        denied: "Sensors refused: play with a finger",
        play: "Play",
        paused: "Paused",
        resume: "Continue",
        again: "Start again",
        levels: "Levels",
        next: "Next level",
        won: "Finished!",
        record: "New best time!",
        time: func(time) return "Time: {time}" end,
        howTo: "How to play",
        help: [
            "Roll the marble to the golden ring without falling. If it falls, it starts again from the last blue ring it touched, and the clock goes on.",
            "With a finger: put it anywhere and slide the way you want to go. The further it goes, the more the world leans.",
            "By tilting: the way the phone is held at the start is level. To take another one, pause and go on.",
            "With a keyboard: the arrows lean the world, P pauses, R starts again.",
            "Orange tiles make the marble jump, brown ones fall away soon after they are touched. The time decides how many stars you get."
        ]
    }
}

useLanguages(MENU_LANGUAGES, mergeTexts(MENU_TEXTS, TEXTS), "marble.lang")
