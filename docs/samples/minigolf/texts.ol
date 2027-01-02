## The texts of the mini-golf, in French (the default) and English. The French strings are the translation the game asks for, not a slip in the language of the repository.

import "../lib/leveltexts.ol"

const TEXTS = {
    fr: {
        title: "Mini-golf",
        goals: func(gold, silver) return "Par {gold}    3 étoiles : {gold} coups    2 étoiles : {silver} coups" end,
        locked: "Finissez d'abord le trou précédent",
        levels: "Trous",
        next: "Trou suivant",
        won: "Dans le trou !",
        strokes: func(n) return if n > 1 then "{n} coups" else "{n} coup" end,
        now: func(n) return "Coups {n}" end,
        par: func(n) return "par {n}" end,
        result: func(text) return "Score : {text}" end,
        ace: "Trou en un !",
        names: ["Eagle !", "Birdie !", "Par !", "Bogey"],
        help: [
            "Envoyez la balle dans le trou en aussi peu de coups que possible. Le par est le nombre de coups d'un bon joueur.",
            "Posez le doigt n'importe où, tirez en arrière comme sur un élastique, puis lâchez. Plus vous tirez loin, plus le coup est fort. Pour annuler, revenez au point de départ avant de lâcher.",
            "Au clavier : gauche et droite visent, haut et bas règlent la force, espace frappe. P met en pause, R recommence.",
            "Une balle trop rapide passe par-dessus le trou. Le sable freine, la glace glisse, les plots ronds renvoient la balle.",
            "Dans l'eau ou hors du terrain, la balle revient d'où elle est partie, et cela coûte un coup de plus."
        ]
    },
    en: {
        title: "Mini-golf",
        goals: func(gold, silver) return "Par {gold}    3 stars: {gold} strokes    2 stars: {silver} strokes" end,
        locked: "Finish the hole before it first",
        levels: "Holes",
        next: "Next hole",
        won: "In the hole!",
        strokes: func(n) return if n > 1 then "{n} strokes" else "{n} stroke" end,
        now: func(n) return "Shots {n}" end,
        par: func(n) return "par {n}" end,
        result: func(text) return "Score: {text}" end,
        ace: "Hole in one!",
        names: ["Eagle!", "Birdie!", "Par!", "Bogey"],
        help: [
            "Send the ball into the hole in as few strokes as you can. The par is what a good player needs.",
            "Put a finger anywhere, pull back as on a rubber band, then let go. The further you pull, the stronger the stroke. To give it up, come back to where you began before you let go.",
            "With a keyboard: left and right aim, up and down set the strength, space strikes. P pauses, R starts again.",
            "A ball that is too fast jumps over the hole. Sand slows it down, ice lets it slide, and the round posts throw it back.",
            "In the water or off the course, the ball goes back to where it was struck from, and it costs one more stroke."
        ]
    }
}

useLevelTexts(TEXTS, "minigolf.lang")
