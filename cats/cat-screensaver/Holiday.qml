import QtQuick
import QtQuick.Particles

// Holiday scenery behind the cat, one per screen (Christmas is drawn in shell.qml).
// theme: newyear lantern dragonboat midautumn halloween valentine.
// mainSide is the rightmost screen, which gets the big set piece.
// Sprites: tools/gen_holidays.py -> sprites/holiday/.
Item {
    id: h
    property string theme: ""
    property int px: 4
    property real floorY: height * 0.9
    property int tick: 0
    property bool mainSide: true

    function spr(n) { return Qt.resolvedUrl("sprites/holiday/" + n + ".png") }

    readonly property var look: ({
        newyear:    { sky: ["#1c0306", "#3d0a10", "#5e1218"], floor: "#3a1410", edge: "#7a2a1c" },
        lantern:    { sky: ["#070818", "#141a3e", "#2a2552"], floor: "#1c1a30", edge: "#3a3560" },
        dragonboat: { sky: ["#0b1a2a", "#163a4e", "#2a6070"], floor: "#2f5a2c", edge: "#5a8a40" },
        midautumn:  { sky: ["#030716", "#0c1638", "#1a2450"], floor: "#1a2230", edge: "#34405a" },
        halloween:  { sky: ["#0c0414", "#22103a", "#3c1a50"], floor: "#1a1020", edge: "#3a2440" },
        valentine:  { sky: ["#1a0614", "#3c1030", "#5c1a48"], floor: "#2c1024", edge: "#6a2a50" }
    })[theme] || { sky: ["#000", "#000", "#000"], floor: "#000", edge: "#000" }

    // sky
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: h.look.sky[0] }
            GradientStop { position: 0.7; color: h.look.sky[1] }
            GradientStop { position: 1.0; color: h.look.sky[2] }
        }
    }

    // stars on the night skies
    Repeater {
        model: ["lantern", "midautumn", "halloween", "valentine"].indexOf(h.theme) >= 0 ? 60 : 0
        Rectangle {
            readonly property int ph: Math.floor(Math.random() * 6)
            readonly property int sp: 1 + Math.floor(Math.random() * 4)
            width: Math.random() < 0.2 ? h.px : h.px / 2
            height: width
            color: "#fff6d8"
            x: Math.round(Math.random() * h.width)
            y: Math.round(Math.random() * h.floorY * 0.6) + 40
            opacity: [0.25, 0.45, 0.7, 0.85, 0.7, 0.45][(Math.floor(h.tick / sp) + ph) % 6]
        }
    }

    // ---- big pieces in the sky ----

    // Mid-Autumn: a huge full moon with the Jade Rabbit; Lantern Festival: a smaller one
    Item {
        visible: (h.theme === "midautumn" && h.mainSide) || h.theme === "lantern" && !h.mainSide
        readonly property real s: h.theme === "midautumn" ? 6 : 3
        x: Math.round(h.width * (h.theme === "midautumn" ? 0.62 : 0.7))
        y: Math.round(h.height * 0.1)
        width: 48 * h.px * s / 4
        height: width
        Repeater {
            model: [[1.9, 0.06], [1.5, 0.08], [1.2, 0.12]]
            Rectangle {
                required property var modelData
                anchors.centerIn: parent
                width: parent.width * modelData[0]; height: width; radius: width / 2
                color: "#ffe6a8"; opacity: modelData[1]
            }
        }
        Image { anchors.fill: parent; source: h.spr("moon"); smooth: false }
    }

    // Halloween: a low orange moon with a bat across it
    Item {
        visible: h.theme === "halloween" && h.mainSide
        x: Math.round(h.width * 0.12); y: Math.round(h.height * 0.12)
        width: 48 * h.px * 1.25; height: width
        Rectangle { anchors.centerIn: parent; width: parent.width * 1.5; height: width; radius: width / 2; color: "#ff9a3c"; opacity: 0.08 }
        Rectangle { anchors.fill: parent; radius: width / 2; color: "#f4a24a" }
        Rectangle { x: parent.width * 0.2; y: parent.height * 0.3; width: parent.width * 0.16; height: width; radius: width / 2; color: "#e08a36" }
        Rectangle { x: parent.width * 0.6; y: parent.height * 0.55; width: parent.width * 0.2; height: width; radius: width / 2; color: "#e08a36" }
        Image { source: h.spr("bat"); smooth: false; width: 12 * h.px * 2; height: 6 * h.px * 2; x: parent.width * 0.35; y: parent.height * 0.36
                transform: Scale { origin.y: 6 * h.px; yScale: (h.tick % 4 < 2) ? 1 : 0.6 } }
    }

    // Halloween: cobwebs in the top corners
    Image { visible: h.theme === "halloween"; source: h.spr("web"); smooth: false; width: 30 * h.px * 1.5; height: width; x: 0; y: 0; opacity: 0.6 }
    Image { visible: h.theme === "halloween"; source: h.spr("web"); smooth: false; width: 30 * h.px * 1.5; height: width; x: h.width - width; y: 0; mirror: true; opacity: 0.6 }

    // Valentine: a big heart beating in the sky
    Image {
        visible: h.theme === "valentine" && h.mainSide
        source: h.spr("heart"); smooth: false
        width: 7 * h.px * 9; height: 6 * h.px * 9
        x: Math.round(h.width * 0.66 - width / 2); y: Math.round(h.height * 0.14)
        scale: (h.tick % 6 === 0 || h.tick % 6 === 2) ? 1.08 : 1
        opacity: 0.9
    }

    // New Year: a 福 diamond upside down (福到了, "luck has arrived") between couplets
    Item {
        visible: h.theme === "newyear" && h.mainSide
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(h.height * 0.1)
        width: 220; height: 220
        Rectangle {
            anchors.centerIn: parent
            width: 150; height: 150; rotation: 45
            color: "#c8202e"; border.color: "#ffce40"; border.width: 6
        }
        Text {
            anchors.centerIn: parent
            text: "福"; rotation: 180
            color: "#ffce40"; font.pixelSize: 110; font.bold: true
        }
    }
    Repeater {                      // couplets either side of it
        model: h.theme === "newyear" && h.mainSide ? [["春滿乾坤福滿門", 0.28], ["天增歲月人增壽", 0.72]] : []
        Rectangle {
            id: couplet
            required property var modelData
            readonly property var chars: modelData[0].split("")
            x: Math.round(h.width * modelData[1] - width / 2)
            y: Math.round(h.height * 0.08)
            width: 70; height: col.implicitHeight + 24
            color: "#c8202e"; border.color: "#8a1420"; border.width: 3
            Column {
                id: col
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: couplet.chars
                    Text { required property string modelData; text: modelData; color: "#ffce40"; font.pixelSize: 44; font.bold: true }
                }
            }
        }
    }

    // ---- along the top: a string of hanging things ----
    Item {
        id: garland
        anchors.fill: parent
        readonly property string item: ({ newyear: "lantern", lantern: "lantern", dragonboat: "zongzi", valentine: "heart" })[h.theme] || ""
        readonly property real gap: ({ lantern: 150, newyear: 240, dragonboat: 110, valentine: 70 })[h.theme] || 100
        readonly property real seg: 320
        visible: item !== ""
        function sag(x) { return 10 + 30 * Math.sin(Math.PI * ((x % seg) / seg)) }
        Canvas {
            anchors.fill: parent
            property string cord: h.theme === "valentine" ? "#e06a90" : "#d8a040"
            onCordChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d"), p = h.px / 2
                ctx.reset()
                ctx.fillStyle = cord
                for (let x = 0; x < width; x += p) ctx.fillRect(x, Math.round(garland.sag(x) / p) * p, p, p)
            }
        }
        Repeater {
            model: garland.visible ? Math.ceil(h.width / garland.gap) : 0
            Image {
                required property int index
                readonly property real bx: index * garland.gap + garland.gap / 2
                source: h.spr(garland.item); smooth: false
                readonly property real k: garland.item === "lantern" ? (h.theme === "newyear" ? 1.5 : 1) : 1
                width: sourceSize.width * h.px * k; height: sourceSize.height * h.px * k
                x: Math.round(bx - width / 2)
                y: Math.round(garland.sag(bx))
                // a gentle sway, each a little out of step
                rotation: Math.sin((h.tick + index * 3) / 6) * 4
                transformOrigin: Item.Top
            }
        }
    }

    // New Year: strings of firecrackers hanging at the screen's sides
    Repeater {
        model: h.theme === "newyear" ? [0.04, 0.96] : []
        Image {
            required property real modelData
            source: h.spr("firecrackers"); smooth: false
            width: 10 * h.px * 1.5; height: 44 * h.px * 1.5
            x: Math.round(h.width * modelData - width / 2); y: 60
        }
    }

    // ---- falling (or rising) things ----
    // up to two kinds per theme: [sprite, how many (per 1000 px of width, per s), speed px/s, rises]
    // The p_*.png copies are pre-enlarged and square (see gen_holidays.py).
    ParticleSystem {
        id: sky
        anchors.fill: parent
        running: h.visible && conf.length > 0
        readonly property var conf: ({
            newyear:   [["smallenv", 0.45, 70, false], ["coin", 0.3, 95, false]],
            lantern:   [["skylantern", 0.18, 26, true]],
            halloween: [["bat", 0.5, 140, false]],
            valentine: [["heart", 0.6, 50, false]]
        })[h.theme] || []
        readonly property var a: conf.length > 0 ? conf[0] : ["coin", 0, 1, false]
        readonly property var b: conf.length > 1 ? conf[1] : ["coin", 0, 1, false]
        ImageParticle { groups: ["a"]; source: h.spr("p_" + sky.a[0]); entryEffect: ImageParticle.None }
        ImageParticle { groups: ["b"]; source: h.spr("p_" + sky.b[0]); entryEffect: ImageParticle.None }
        component Drop: Emitter {
            property var c
            readonly property bool rise: c[3]
            readonly property bool bats: c[0] === "bat"
            enabled: c[1] > 0
            x: bats ? -60 : 0
            y: bats ? h.height * 0.08 : (rise ? h.floorY - 20 : -60)
            width: bats ? 1 : h.width
            height: bats ? h.height * 0.35 : 1
            emitRate: Math.max(0.001, h.width / 1000 * c[1])
            lifeSpan: (bats ? h.width + 120 : h.floorY + 80) / c[2] * 1000
            startTime: bats ? 0 : 60000              // start with the sky already full
            size: ({ smallenv: 42, coin: 30, skylantern: 80, bat: 96, heart: 42 })[c[0]] || 32
            velocity: AngleDirection {
                angle: bats ? 0 : (rise ? 270 : 90)
                angleVariation: bats ? 10 : 6
                magnitude: c[2]
                magnitudeVariation: c[2] * 0.3
            }
        }
        Drop { group: "a"; c: sky.a }
        Drop { group: "b"; c: sky.b }
        Wander { xVariance: 24; pace: 14 }
        Age {                                   // things that fall stop at the floor
            enabled: !sky.a[3]
            y: h.floorY + 8; width: parent.width; height: parent.height - y
            lifeLeft: 0; once: true
        }
    }

    // ---- the floor ----
    Rectangle {
        y: h.floorY - h.px; width: h.width; height: h.height - y
        color: h.look.floor
        Rectangle { width: parent.width; height: h.px; color: h.look.edge }
    }

    // Dragon Boat: a river behind the floor, and the boat racing along it
    Item {
        visible: h.theme === "dragonboat"
        y: h.floorY - 54 * h.px; width: h.width; height: 53 * h.px
        Rectangle {
            y: parent.height - 14 * h.px; width: parent.width; height: 14 * h.px
            color: "#1e5a80"
            Repeater {
                model: Math.ceil(h.width / 48)
                Rectangle {
                    required property int index
                    x: index * 48 + ((h.tick * 2 + index * 17) % 48) - 24
                    y: (index % 3) * 4 * h.px + 2 * h.px
                    width: 6 * h.px; height: h.px; color: "#5aaee0"; opacity: 0.7
                }
            }
        }
        Image {
            source: h.spr("boat"); smooth: false
            width: 72 * h.px * 2; height: 20 * h.px * 2
            y: parent.height - height + 4 * h.px
            NumberAnimation on x {
                running: h.visible && h.theme === "dragonboat"
                from: -144 * h.px; to: h.width + 20
                duration: (h.width + 144 * h.px) / 110 * 1000
                loops: Animation.Infinite
            }
            // paddles dip in time
            transform: Translate { y: (h.tick % 4 < 2) ? 0 : h.px }
        }
    }

    // ---- things on the floor ----
    component Prop: Image {
        property real at: 0.5          // fraction of the screen width
        property real k: 1
        smooth: false
        width: sourceSize.width * h.px * k; height: sourceSize.height * h.px * k
        x: Math.round(h.width * at - width / 2)
        y: Math.round(h.floorY - height + h.px)
    }

    // Lantern Festival: a bowl of tangyuan
    Prop { visible: h.theme === "lantern" && h.mainSide; source: h.spr("tangyuan"); at: 0.82; k: 1.5 }
    // Mid-Autumn: mooncakes and pomelos under the moon
    Prop { visible: h.theme === "midautumn" && h.mainSide; source: h.spr("mooncake"); at: 0.86; k: 1.5 }
    Prop { visible: h.theme === "midautumn"; source: h.spr("pomelofruit"); at: h.mainSide ? 0.74 : 0.2; k: 1.6 }
    Prop { visible: h.theme === "midautumn"; source: h.spr("pomelofruit"); at: h.mainSide ? 0.78 : 0.24; k: 1.3 }
    // Halloween: jack-o'-lanterns, the big one glowing
    Item {
        visible: h.theme === "halloween"
        x: Math.round(h.width * (h.mainSide ? 0.8 : 0.15)); y: Math.round(h.floorY - 14 * h.px * 2 + h.px)
        width: 16 * h.px * 2; height: 14 * h.px * 2
        Rectangle {
            anchors.centerIn: parent; width: parent.width * 2.2; height: width; radius: width / 2
            color: "#ff9a3c"; opacity: [0.10, 0.14, 0.12, 0.17][h.tick % 4]
        }
        Image { anchors.fill: parent; source: h.spr("jack"); smooth: false }
    }
    Prop { visible: h.theme === "halloween"; source: h.spr("pumpkin"); at: h.mainSide ? 0.9 : 0.25; k: 1.5 }
    Prop { visible: h.theme === "halloween" && h.mainSide; source: h.spr("pumpkin"); at: 0.68; k: 1.2 }
    // Valentine: roses
    Prop { visible: h.theme === "valentine" && h.mainSide; source: h.spr("rose"); at: 0.84; k: 2 }
    // Dragon Boat: zongzi on the bank
    Prop { visible: h.theme === "dragonboat" && h.mainSide; source: h.spr("zongzi"); at: 0.86; k: 1.5 }
}
