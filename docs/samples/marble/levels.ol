## The levels. A map is read as it is seen from above, the way on being up. A digit is a tile and its height (lib/course.ol, STEP); a space is the void; # a wall; ^ v < > a ramp that goes up that way,
## from the tile at its foot to the one at its head. S is the start, G the goal, c a checkpoint, j a spring and x a tile that crumbles, each as high as the tiles it touches.
## `movers` are the platforms, the lifts and, with `tall`, the pistons (lib/course.ol, readMover). `gold` and `silver` are the times, in seconds, of three and two stars: marble_test.ol plays every
## level to its end, and checks that they can be beaten.

const LEVELS = [
    {
        name: {fr: "Premiers tours", en: "First roll"}, gold: 7, silver: 11,
        map: [
            "#########",
            "#1111111#",
            "#1G11111#",
            "#1111111#",
            "#####111#",
            "    #111#",
            "    #111#",
            "#####111#",
            "#1111111#",
            "#1S11111#",
            "#1111111#",
            "#########"
        ]
    },
    {
        name: {fr: "Sans barrière", en: "No fence"}, gold: 13, silver: 20,
        map: [
            "111111111",
            "1G1   111",
            "111   111",
            "      111",
            "      111",
            "111111111",
            "111111111",
            "111      ",
            "111      ",
            "111111111",
            "111111111",
            "      111",
            "      1S1",
            "      111"
        ]
    },
    {
        name: {fr: "Montagnes russes", en: "Ups and downs"}, gold: 8, silver: 13,
        map: [
            "333      ",
            "3G3      ",
            "333      ",
            "^^^      ",
            "^^^      ",
            "^^^      ",
            "111      ",
            "111      ",
            "vvv      ",
            "vvv      ",
            "vvv      ",
            "333<<<111",
            "333<<<1S1",
            "333<<<111"
        ]
    },
    {
        name: {fr: "Ne traînez pas", en: "Don't linger"}, gold: 9, silver: 14,
        map: [
            "      111",
            "      1G1",
            "      111",
            "      xxx",
            "      xxx",
            "      xxx",
            "111xxx111",
            "1c1xxx111",
            "111xxx111",
            "xxx      ",
            "xxx      ",
            "xxx      ",
            "111      ",
            "1S1      ",
            "111      "
        ]
    },
    {
        name: {fr: "Sur le fil", en: "Tightrope"}, gold: 16, silver: 26,
        map: [
            "    111  ",
            "    1G1  ",
            "    111  ",
            "     1   ",
            " #   1   ",
            "#11111#  ",
            " 1   #   ",
            "111      ",
            "1c1      ",
            "111      ",
            " 1       ",
            " 1    #  ",
            "#111111# ",
            " #    1  ",
            "     111 ",
            "     1S1 ",
            "     111 "
        ]
    },
    {
        name: {fr: "Trampolines", en: "Springs"}, gold: 7, silver: 12,
        map: [
            "44444",
            "44G44",
            "44444",
            "     ",
            "     ",
            " jjj ",
            " 222 ",
            "22222",
            "22c22",
            "22222",
            "     ",
            "     ",
            " jjj ",
            " 111 ",
            " 111 ",
            " 1S1 ",
            " 111 "
        ]
    },
    {
        name: {fr: "Le bac", en: "The ferry"}, gold: 14, silver: 20,
        map: [
            "   111   ",
            "   1G1   ",
            "   111   ",
            "         ",
            "         ",
            "         ",
            "         ",
            "   111   ",
            "   1c1   ",
            "   111   ",
            "         ",
            "         ",
            "   111   ",
            "   1S1   ",
            "   111   "
        ],
        movers: [
            {size: [2.6, 1.96], from: [2.9, 1, 11], to: [6.1, 1, 11], period: 6},
            {size: [2.4, 2], from: [4.5, 1, 6], to: [4.5, 1, 4], period: 6}
        ]
    },
    {
        name: {fr: "Les pistons", en: "Pistons"}, gold: 11, silver: 17,
        map: [
            "  11111  ",
            "  11G11  ",
            "  11111  ",
            "   111   ",
            "   111   ",
            "   111   ",
            "   111   ",
            "   1c1   ",
            "   111   ",
            "   111   ",
            "   111   ",
            "   111   ",
            "   1S1   ",
            "   111   "
        ],
        movers: [
            {size: [2, 0.9], tall: 0.8, from: [1.8, 1, 9.5], to: [7.2, 1, 9.5], period: 4},
            {size: [2, 0.9], tall: 0.8, from: [1.8, 1, 5.5], to: [7.2, 1, 5.5], period: 3.4},
            {size: [2, 0.9], tall: 0.8, from: [7.2, 1, 3.5], to: [1.8, 1, 3.5], period: 3.4}
        ]
    },
    {
        name: {fr: "L'ascenseur", en: "The lift"}, gold: 15, silver: 24,
        map: [
            "   777   ",
            "   7G7   ",
            "   777   ",
            "         ",
            "         ",
            "   333   ",
            "   3c3   ",
            "   333   ",
            "   ^^^   ",
            "   ^^^   ",
            "   111   ",
            "   111   ",
            "         ",
            "         ",
            "   111   ",
            "   1S1   ",
            "   111   "
        ],
        movers: [
            {size: [2, 1.96], from: [2.6, 1, 13], to: [6.4, 1, 13], period: 6},
            {size: [2.9, 1.96], from: [4.5, 3, 4], to: [4.5, 7, 4], period: 6}
        ]
    },
    {
        name: {fr: "Le grand parcours", en: "The long way"}, gold: 28, silver: 42,
        map: [
            "      555",
            "      5G5",
            "      555",
            "      xxx",
            "      xxx",
            "555xxx555",
            "5c5xxx555",
            "555xxx555",
            "         ",
            "         ",
            "222   222",
            "2c2   222",
            "222   222",
            "      ^^^",
            "      ^^^",
            "      111",
            "      111",
            "       1 ",
            "       1 ",
            "      111",
            "      1S1",
            "      111"
        ],
        movers: [
            {size: [2, 2.4], from: [5, 2, 11.5], to: [4, 2, 11.5], period: 4},
            {size: [2.6, 1.96], from: [1.5, 2, 9], to: [1.5, 5, 9], period: 6}
        ]
    }
]
