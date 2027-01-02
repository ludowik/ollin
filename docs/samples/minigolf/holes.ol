## The holes. The map is that of ../lib/course.ol: S is the start, G the hole, s sand, i ice and ~ water. Over it, `planks` are low walls that stand at any angle, [x, z, length, degrees], `posts`
## are round and throw the ball back, [x, z, radius], `bars` turn on the ground, {at: [x, z], arm, period}, and `mills` turn upright, {at: [x, z], arm, period}: their sails close the way under them.
## A period below 0 turns the other way. `gold` is the par, which gives three stars, and `silver` a stroke more: minigolf_test.ol plays every hole in its par.

const HOLES = [
    {
        name: {fr: "Tout droit", en: "Straight on"}, gold: 2, silver: 3,
        map: [
            "#####",
            "#111#",
            "#1G1#",
            "#111#",
            "#111#",
            "#111#",
            "#111#",
            "#111#",
            "#1S1#",
            "#111#",
            "#####"
        ]
    },
    {
        name: {fr: "Le coude", en: "The bend"}, gold: 2, silver: 3,
        map: [
            "#########",
            "#1111111#",
            "#1G11111#",
            "#1111111#",
            "#####111#",
            "    #111#",
            "    #111#",
            "    #111#",
            "    #1S1#",
            "    #111#",
            "    #####"
        ],
        planks: [[7.4, 1.6, 1.7, 45]]
    },
    {
        name: {fr: "La colline", en: "The hill"}, gold: 2, silver: 3,
        map: [
            "#####",
            "#111#",
            "#1G1#",
            "#111#",
            "#vvv#",
            "#vvv#",
            "#333#",
            "#333#",
            "#^^^#",
            "#^^^#",
            "#111#",
            "#1S1#",
            "#111#",
            "#####"
        ]
    },
    {
        name: {fr: "Le bac à sable", en: "The sandpit"}, gold: 3, silver: 4,
        map: [
            "#########",
            "#1111111#",
            "#111G111#",
            "#1111111#",
            "#1sssss1#",
            "#1sssss1#",
            "#1sssss1#",
            "#1111111#",
            "#1111111#",
            "#111S111#",
            "#1111111#",
            "#########"
        ],
        planks: [[1.55, 2, 1.5, -45], [7.45, 2, 1.5, 45]]
    },
    {
        name: {fr: "Le moulin", en: "The windmill"}, gold: 3, silver: 4,
        map: [
            "#######",
            "#11111#",
            "#11G11#",
            "#11111#",
            "#11111#",
            "###1###",
            "#11111#",
            "#11111#",
            "#11111#",
            "#11S11#",
            "#11111#",
            "#######"
        ],
        mills: [{at: [3.5, 6.2], arm: 1.3, period: 5}]
    },
    {
        name: {fr: "La patinoire", en: "The ice rink"}, gold: 3, silver: 4,
        map: [
            "#########",
            "#1111111#",
            "#1G11111#",
            "#1111111#",
            "#iiiiiii#",
            "#iiiiiii#",
            "#iiiiiii#",
            "#iiiiiii#",
            "#1111111#",
            "#11111S1#",
            "#1111111#",
            "#########"
        ],
        posts: [[4.5, 6, 0.45], [2.5, 5, 0.35], [6.5, 5, 0.35], [2.5, 7.2, 0.35], [6.5, 7.2, 0.35]]
    },
    {
        name: {fr: "L'étang", en: "The pond"}, gold: 3, silver: 4,
        map: [
            "#########",
            "#1111111#",
            "#11111G1#",
            "#1111111#",
            "#~~~~11~#",
            "#~~~~11~#",
            "#1111111#",
            "#1111111#",
            "#~11~~~~#",
            "#~11~~~~#",
            "#1111111#",
            "#1S11111#",
            "#1111111#",
            "#########"
        ]
    },
    {
        name: {fr: "Les tourniquets", en: "The turnstiles"}, gold: 3, silver: 4,
        map: [
            "#######",
            "#11111#",
            "#11G11#",
            "#11111#",
            "#11111#",
            "#11111#",
            "#11111#",
            "#11111#",
            "#11111#",
            "#11111#",
            "#11S11#",
            "#11111#",
            "#######"
        ],
        bars: [{at: [2.4, 7.5], arm: 1.2, period: 6}, {at: [4.6, 5], arm: 1.2, period: -5}]
    },
    {
        name: {fr: "Le sommet", en: "The summit"}, gold: 4, silver: 5,
        map: [
            "#########",
            "#55555~~#",
            "#5G555~~#",
            "#55555~~#",
            "#~~^^^~~#",
            "#~~^^^~~#",
            "#~~33333#",
            "#~~33333#",
            "######^^#",
            "#ssss#^^#",
            "#1111111#",
            "#1S11111#",
            "#1111111#",
            "#########"
        ],
        posts: [[4.5, 2.5, 0.35]],
        bars: [{at: [5.6, 11.5], arm: 0.9, period: 5}]
    }
]
