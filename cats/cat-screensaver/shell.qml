import QtQuick
import QtQuick.Particles
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

// Cat screensaver (art: MrMask, see CREDITS.txt). Separate from the desktop cat.
// After the idle time set in ~/.config/omarchy/shell.json (idle.screensaver, in
// seconds; 0 turns it off) every screen goes dark and a cat plays with a wind-up
// toy mouse along the bottom: it stalks it, chases it, pounces, pins it, swats it
// flying, and naps when it has had enough until the mouse twitches.
// Any key, click, scroll or mouse movement ends it. It stays out of the way of
// the lock screen.
//
// Christmas (Dec 1 to Jan 6, or forced with the theme command below): a starry
// navy sky, falling snow, a snowy floor, a string of lights along the top, a tree
// with twinkling lights on the rightmost screen and a street lamp and snowman on
// the others; the cat and the mouse wear Santa hats. Sprites: tools/gen_xmas.py
//
// Other holidays, by date in auto (scenery in Holiday.qml, sprites from tools/gen_holidays.py):
//   newyear     Lunar New Year, a week either side of New Year's Eve: lanterns, firecrackers,
//               an upside-down 福 between couplets, falling red envelopes and coins; the cat
//               wears a red cap and plays with a red envelope
//   lantern     Lantern Festival (1st month, 15th day, -2..+1): lanterns, sky lanterns rising,
//               a moon, a bowl of tangyuan
//   dragonboat  Dragon Boat Festival (5th month, 5th day, -3..+1): a river with a dragon boat
//               racing along it, zongzi; the cat plays with a zongzi
//   midautumn   Mid-Autumn Festival (8th month, 15th day, -5..+1): a huge full moon with the
//               Jade Rabbit, mooncakes, pomelos; the cat wears a pomelo-peel hat
//   halloween   Oct 20 - 31: an orange moon, bats, cobwebs, jack-o'-lanterns; a witch's hat
//   valentine   Feb 12 - 14 (ahead of New Year if they meet): falling hearts, roses, a big
//               beating heart; a heart headband
// The lunar dates are listed for 2026 - 2035 (lunarDates below).
// Theme:       "saverTheme" in ~/.config/omarchy/cat.json (the bar's cat card sets it), or for now
//              qs -p ~/.local/share/cat-screensaver/shell.qml ipc call catsaver theme <name|plain|auto>
//
// Start now:   qs -p ~/.local/share/cat-screensaver/shell.qml ipc call catsaver start
// Stop:        qs -p ~/.local/share/cat-screensaver/shell.qml ipc call catsaver stop
// Run it:      quickshell --no-duplicate --path ~/.local/share/cat-screensaver/shell.qml
ShellRoot {
    id: root

    readonly property int px: 4                 // screen pixels per sprite pixel
    readonly property int spriteW: 44
    readonly property int catW: spriteW * px
    readonly property real stride: 2 * px       // distance per walk frame, so feet don't slide
    readonly property int graceMs: 1500         // ignore input right after it starts

    property int idleSeconds: 150
    property bool active: false
    property real startedMs: 0
    property string forceMode: ""
    property string themeMode: "auto"           // auto: by date; plain; or a holiday's name
    property string theme: ""                   // the one in use: "" (plain) or a holiday
    readonly property bool xmas: theme === "christmas"
    readonly property var holidays: ["christmas", "newyear", "lantern", "dragonboat", "midautumn", "halloween", "valentine"]

    // Lunar New Year's Eve, Dragon Boat and Mid-Autumn Festival (Gregorian), 2026 - 2035
    readonly property var lunarDates: ({
        2026: ["2026-02-16", "2026-06-19", "2026-09-25"], 2027: ["2027-02-05", "2027-06-09", "2027-09-15"],
        2028: ["2028-01-25", "2028-05-28", "2028-10-03"], 2029: ["2029-02-12", "2029-06-16", "2029-09-22"],
        2030: ["2030-02-02", "2030-06-05", "2030-09-12"], 2031: ["2031-01-22", "2031-06-24", "2031-10-01"],
        2032: ["2032-02-10", "2032-06-12", "2032-09-19"], 2033: ["2033-01-30", "2033-06-01", "2033-09-08"],
        2034: ["2034-02-18", "2034-06-20", "2034-09-27"], 2035: ["2035-02-07", "2035-06-10", "2035-09-16"]
    })
    function dayDiff(d, iso) {                 // whole days from the date iso to d
        const p = iso.split("-"), t = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]))
        const a = new Date(d.getFullYear(), d.getMonth(), d.getDate())
        return Math.round((a - t) / 86400000)
    }
    function holidayOn(d) {
        const m = d.getMonth() + 1, day = d.getDate()
        if (m === 2 && day >= 12 && day <= 14) return "valentine"
        const l = lunarDates[d.getFullYear()]
        if (l) {
            const eve = dayDiff(d, l[0])
            if (eve >= -7 && eve <= 7) return "newyear"
            if (eve >= 13 && eve <= 16) return "lantern"     // the 15th is 15 days after the eve
            const boat = dayDiff(d, l[1]); if (boat >= -3 && boat <= 1) return "dragonboat"
            const moon = dayDiff(d, l[2]); if (moon >= -5 && moon <= 1) return "midautumn"
        }
        if (m === 10 && day >= 20) return "halloween"
        if (m === 12 || (m === 1 && day <= 6)) return "christmas"
        return ""
    }
    function updateTheme() {
        if (themeMode === "plain") theme = ""
        else if (holidays.indexOf(themeMode) >= 0) theme = themeMode
        else theme = holidayOn(new Date())
    }
    onThemeModeChanged: updateTheme()

    function start() {
        if (active) return
        updateTheme()
        startedMs = Date.now()
        active = true
    }
    function stop(why) {
        if (!active) return
        console.log("[catsaver] stop: " + (why || "?") + " after " + ((Date.now() - startedMs) / 1000).toFixed(1) + " s")
        active = false
    }
    function inGrace() { return Date.now() - startedMs < graceMs }

    // Coat, shared with the desktop cat: ~/.config/omarchy/cat.json ({"coat": "calico"}).
    property string coat: "ginger"
    readonly property string coatDir: coat === "ginger" ? "sprites/" : "sprites-" + coat + "/"
    FileView {
        path: Quickshell.env("HOME") + "/.config/omarchy/cat.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let c = "ginger", t = "auto"
            try { const j = JSON.parse(text()); c = String(j.coat || "ginger"); t = String(j.saverTheme || "auto") } catch (e) {}
            root.coat = ["ginger", "tuxedo", "white", "calico"].indexOf(c) >= 0 ? c : "ginger"
            root.themeMode = t === "plain" || root.holidays.indexOf(t) >= 0 ? t : "auto"
        }
        onLoadFailed: { root.coat = "ginger"; root.themeMode = "auto" }
    }

    // ---- settings: follow Omarchy's idle.screensaver ----
    FileView {
        id: cfg
        path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const idle = JSON.parse(text()).idle || {}
                const n = Number(idle.screensaver)
                root.idleSeconds = idle.screensaver === undefined || !isFinite(n) ? 150 : Math.max(0, Math.round(n))
            } catch (e) {
                root.idleSeconds = 150
            }
        }
    }

    IdleMonitor {
        id: idle
        enabled: root.idleSeconds > 0
        timeout: Math.max(1, root.idleSeconds)
        respectInhibitors: true                 // videos, calls, `omarchy toggle idle`
        onIsIdleChanged: {
            if (isIdle) lockCheck.check(true)
            else if (root.active && !root.inGrace()) root.stop("activity")
        }
    }

    // Ask Omarchy before showing: never over (or under) the lock screen, and not
    // while Omarchy's idle is off — the bar's stay-awake switch, or an app holding
    // a screensaver inhibit (a video playing in the browser). Those live in
    // Omarchy's own idle service, which our IdleMonitor can't see.
    Process {
        id: lockCheck
        property bool startAfter: false
        function check(andStart) {
            if (running) return
            startAfter = andStart
            running = true
        }
        command: ["bash", "-c", "omarchy-shell idle status 2>/dev/null | tr -d '\\n'; echo; omarchy-shell lock isLocked 2>/dev/null"]
        stdout: StdioCollector { id: lockOut; waitForEnd: true }
        onExited: {
            const lines = lockOut.text.split("\n")
            const locked = (lines[1] || "").trim() === "true"
            let idleAllowed = true                     // if Omarchy can't be asked, go by our own idle timer
            try { idleAllowed = JSON.parse(lines[0]).enabled !== false } catch (e) {}
            if (locked) root.stop("locked")
            else if (startAfter && !idleAllowed) console.log("[catsaver] idle but Omarchy idle is off (stay-awake or an inhibit): not starting")
            else if (startAfter) root.start()
        }
    }
    Timer {
        interval: 2000
        repeat: true
        running: root.active
        onTriggered: lockCheck.check(false)
    }

    IpcHandler {
        target: "catsaver"
        function start(): void { root.start() }
        function stop(): void { root.stop("ipc") }
        // test: act as if the idle timeout just fired (asks Omarchy first, like the real thing)
        function idleNow(): void { lockCheck.check(true) }
        // debug: "play" (chase now) or "sleep"
        function mode(m: string): void { root.forceMode = ""; root.forceMode = m }
        // a holiday's name, "plain" or "auto" (until cat.json changes)
        function theme(m: string): void { root.themeMode = m; root.updateTheme() }
        function currentTheme(): string { return root.theme }
        function state(): string {
            return JSON.stringify({ active: root.active, idleSeconds: root.idleSeconds, idle: idle.isIdle })
        }
    }

    // ---------------- one dark window per screen while active ----------------
    Variants {
        model: root.active ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "cat-screensaver"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property real floorY: height - Math.round(height * 0.1)   // same as play.floorY
            // Twinkle clock for stars and lights: a few steps a second, not every frame.
            property int tick: 0
            Timer {
                interval: 160
                repeat: true
                running: root.theme !== ""
                onTriggered: win.tick++
            }

            Rectangle {
                id: shade
                anchors.fill: parent
                color: "#000000"
                opacity: 0
                Component.onCompleted: opacity = 0.98
                Behavior on opacity { NumberAnimation { duration: 1200; easing.type: Easing.OutCubic } }

                Rectangle {                                     // winter night sky
                    anchors.fill: parent
                    visible: root.xmas
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#050a1c" }
                        GradientStop { position: 0.7; color: "#0e1d3e" }
                        GradientStop { position: 1.0; color: "#16284f" }
                    }
                }
            }

            // ---- input: anything real ends it ----
            Item {
                anchors.fill: parent
                focus: true
                Keys.onPressed: function(event) { event.accepted = true; if (!root.inGrace()) root.stop("key") }
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons
                cursorShape: Qt.BlankCursor
                property real x0: NaN
                property real y0: NaN
                onPositionChanged: function(mouse) {
                    if (isNaN(x0)) { x0 = mouse.x; y0 = mouse.y; return }
                    if (Math.abs(mouse.x - x0) + Math.abs(mouse.y - y0) > 12 && !root.inGrace()) root.stop("pointer moved")
                }
                onPressed: if (!root.inGrace()) root.stop("click")
                onWheel: if (!root.inGrace()) root.stop("scroll")
            }

            // ---- Christmas: sky, lights, tree and snow behind the cat ----
            Item {
                id: xmasBack
                anchors.fill: parent
                // One scene across the screens: the tree and presents on the rightmost
                // screen, a street lamp and a snowman on the others.
                readonly property bool treeSide: {
                    let right = -Infinity
                    for (const s of Quickshell.screens) right = Math.max(right, s.x)
                    return win.modelData.x >= right
                }
                visible: root.xmas
                opacity: shade.opacity / 0.98

                Repeater {                                      // stars
                    model: root.xmas ? 70 : 0
                    Rectangle {
                        readonly property int ph: Math.floor(Math.random() * 6)
                        readonly property int sp: 1 + Math.floor(Math.random() * 4)
                        width: Math.random() < 0.2 ? root.px : root.px / 2
                        height: width
                        color: "#fff6d8"
                        x: Math.round(Math.random() * xmasBack.width)
                        y: Math.round(Math.random() * win.floorY * 0.6) + 40
                        opacity: [0.25, 0.45, 0.7, 0.85, 0.7, 0.45][(Math.floor(win.tick / sp) + ph) % 6]
                    }
                }

                // string of lights along the top, sagging between hooks
                Item {
                    id: garland
                    anchors.fill: parent
                    readonly property real seg: 320
                    function sag(x) { return 10 + 34 * Math.sin(Math.PI * ((x % seg) / seg)) }
                    Canvas {
                        anchors.fill: parent
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d"), p = root.px / 2
                            ctx.reset()
                            ctx.fillStyle = "#24543a"
                            for (let x = 0; x < width; x += p)
                                ctx.fillRect(x, Math.round(garland.sag(x) / p) * p, p, p)
                        }
                    }
                    Repeater {
                        model: root.xmas ? Math.ceil(garland.width / 64) : 0
                        Item {
                            required property int index
                            readonly property real bx: index * 64 + 32
                            readonly property color c: ["#ff4a5a", "#ffd34a", "#4ade80", "#5aa8ff", "#ff8ad8"][index % 5]
                            readonly property bool on: (Math.floor(win.tick / 3) + index) % 4 !== 0
                            x: Math.round(bx - root.px)
                            y: Math.round(garland.sag(bx) / root.px) * root.px
                            Rectangle {                         // glow
                                x: -root.px * 2; y: root.px * 0.5
                                width: root.px * 6; height: root.px * 6
                                radius: width / 2
                                color: parent.c
                                opacity: parent.on ? 0.22 : 0.04
                            }
                            Rectangle { width: root.px * 2; height: root.px; color: "#6b7a72" }
                            Rectangle {
                                y: root.px
                                width: root.px * 2; height: root.px * 3
                                color: parent.c
                                opacity: parent.on ? 1 : 0.35
                            }
                        }
                    }
                }

                // far snow, small and slow; particles run in C++, not per-frame JS
                ParticleSystem {
                    anchors.fill: parent
                    running: root.xmas
                    ImageParticle {
                        source: Qt.resolvedUrl("sprites/flake.png")
                        color: "#dbe6f7"
                        alpha: 0.5
                        entryEffect: ImageParticle.None
                    }
                    Emitter {
                        y: -10
                        width: parent.width
                        height: 1
                        emitRate: parent.width / 16 * 32 / (win.floorY + 10)  // about width/16 flakes in the air
                        lifeSpan: (win.floorY + 10) / 18 * 1000
                        startTime: 60000                                      // start with the sky already full
                        size: root.px
                        velocity: AngleDirection { angle: 90; magnitude: 32; magnitudeVariation: 14 }
                    }
                    Wander { xVariance: 20; pace: 12 }
                    Age {                                                     // melt into the floor
                        y: win.floorY
                        width: parent.width
                        height: parent.height - y
                        lifeLeft: 0
                        once: true
                    }
                }

                Canvas {                                        // snowy floor
                    x: 0
                    y: win.floorY - root.px * 3
                    width: parent.width
                    height: parent.height - y
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d"), p = root.px
                        ctx.reset()
                        ctx.fillStyle = "#dfe8f4"
                        ctx.fillRect(0, 3 * p, width, height)
                        for (let x = 0; x < width; x += p) {
                            const b = Math.round(1.5 + 1.5 * Math.sin(x / 53) * Math.sin(x / 131 + 2))
                            if (b > 0) ctx.fillRect(x, (3 - b) * p, p, b * p)
                        }
                        ctx.fillStyle = "#b8c9e0"
                        for (let x = 0; x < width; x += p) {
                            const d = Math.round(9 + 2 * Math.sin(x / 71) + Math.sin(x / 23))
                            ctx.fillRect(x, d * p, p, height)
                        }
                        ctx.fillStyle = "#ffffff"
                        for (let i = 0; i < width / 30; i++)
                            ctx.fillRect(Math.floor(Math.random() * width / p) * p, (4 + Math.floor(Math.random() * 4)) * p, p, p)
                    }
                }

                // street lamp (14x79 sprite) with a warm pool of light on the snow
                Item {
                    visible: !xmasBack.treeSide
                    x: Math.round(xmasBack.width * 0.06)
                    y: Math.round(win.floorY - 79 * root.px + 2 * root.px)
                    width: 14 * root.px
                    height: 79 * root.px
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height - 3 * root.px
                        width: 70 * root.px; height: 6 * root.px
                        radius: height / 2
                        color: "#ffcf6b"
                        opacity: 0.16
                    }
                    Repeater {
                        model: [[34, 0.05], [22, 0.08], [12, 0.14]]
                        Rectangle {
                            required property var modelData
                            width: modelData[0] * root.px; height: width
                            radius: width / 2
                            x: 7 * root.px - width / 2
                            y: 6.5 * root.px - width / 2
                            color: "#ffcf6b"
                            opacity: modelData[1]
                        }
                    }
                    Image {
                        anchors.fill: parent
                        source: Qt.resolvedUrl("sprites/lamp.png")
                        smooth: false
                    }
                }

                Image {                                         // snowman (46x66 sprite)
                    visible: !xmasBack.treeSide
                    source: Qt.resolvedUrl("sprites/snowman.png")
                    smooth: false
                    width: 46 * root.px
                    height: 66 * root.px
                    x: Math.round(xmasBack.width * 0.14)
                    y: Math.round(win.floorY - height + 2 * root.px)
                }

                Image {                                         // tree (71x104 sprite)
                    id: tree
                    visible: xmasBack.treeSide
                    source: Qt.resolvedUrl("sprites/tree.png")
                    smooth: false
                    width: 71 * root.px
                    height: 104 * root.px
                    x: Math.round(xmasBack.width * 0.8 - width / 2)
                    y: Math.round(win.floorY - height + 4 * root.px)

                    Repeater {
                        model: [[28,20],[33,18],[38,17],[28,29],[33,27],[38,26],[43,27],[48,28],[23,42],[28,40],[33,39],[38,39],[43,39],[48,39],[18,57],[23,55],[28,53],[33,52],[38,52],[43,52],[48,52],[53,53],[13,72],[18,70],[23,69],[28,68],[33,68],[38,67],[43,67],[48,67],[53,68],[8,90],[13,88],[18,87],[23,86],[28,85],[33,84],[38,84],[43,83],[48,84],[53,84],[58,85],[63,85]]
                        Item {
                            required property var modelData
                            required property int index
                            readonly property color c: ["#ffe27a", "#ff5a6a", "#7ee0ff", "#ffe27a", "#9dff8a"][index % 5]
                            readonly property real glow: [0.15, 0.5, 1, 0.5][(Math.floor(win.tick / 2) + index * 3) % 4]
                            x: modelData[0] * root.px
                            y: modelData[1] * root.px
                            Rectangle {
                                x: -root.px; y: -root.px
                                width: root.px * 3; height: root.px * 3
                                color: parent.c
                                opacity: 0.25 * parent.glow
                            }
                            Rectangle {
                                width: root.px; height: root.px
                                color: parent.c
                                opacity: 0.45 + 0.55 * parent.glow
                            }
                        }
                    }
                }

                Image {                                         // presents
                    visible: xmasBack.treeSide
                    source: Qt.resolvedUrl("sprites/gifts.png")
                    smooth: false
                    width: 28 * root.px
                    height: 14 * root.px
                    x: Math.round(tree.x + tree.width * 0.6)
                    y: Math.round(win.floorY - height + root.px)
                }
            }

            // ---- other holidays ----
            Holiday {
                anchors.fill: parent
                visible: root.theme !== "" && !root.xmas
                theme: root.xmas ? "" : root.theme
                px: root.px
                floorY: win.floorY
                tick: win.tick
                mainSide: xmasBack.treeSide
                opacity: shade.opacity / 0.98
            }

            // ---- the cat and its toy mouse ----
            // Positions are in screen px; "lift" is height above the floor line.
            // Sprites face right; dir -1 mirrors them.
            Item {
                id: play
                anchors.fill: parent
                opacity: shade.opacity / 0.98

                readonly property real floorY: height - Math.round(height * 0.1)
                readonly property real pawX: 40 * root.px          // front paw, sprite-local (facing right)
                readonly property real mouseW: 18 * root.px
                readonly property real mouseH: 12 * root.px
                readonly property real lo: 30
                readonly property real hi: width - 30

                // cat: watch chase pounce pin sleep
                property string catMode: "watch"
                property real catX: width * (0.15 + 0.2 * Math.random())   // left edge
                property int catDir: 1
                property real catLift: 0
                property real catT: 0
                property real catDur: 2.5
                property real walkDist: 0
                property real hopFrom: 0
                property real hopTo: 0
                property int rounds: 0
                property int roundsToNap: 4 + Math.floor(Math.random() * 4)

                // toy mouse: still run flung pinned
                property string mouseMode: "still"
                property real mouseX: width * (0.55 + 0.25 * Math.random()) // centre
                property real mouseLift: 0
                property int mouseDir: -1
                property real mouseVX: 0
                property real mouseVY: 0
                property real mouseSpin: 0
                property real mouseRot: 0
                property real mouseSpeed: 0
                property real mouseT: 0
                property real mouseDur: 1.5
                property real mouseDist: 0

                function rnd(a, b) { return a + Math.random() * (b - a) }
                function catPaw() { return catX + (catDir > 0 ? pawX : root.catW - pawX) }
                function catCentre() { return catX + root.catW / 2 }

                function setCat(m, dur) { catMode = m; catT = 0; catDur = dur || 0 }
                function setMouse(m, dur) { mouseMode = m; mouseT = 0; mouseDur = dur || 0 }

                function fling(power) {
                    // swat it toward open floor most of the time, so play doesn't get stuck in a corner
                    const open = mouseX < width / 2 ? 1 : -1
                    const dir = Math.random() < 0.7 ? open : catDir
                    mouseVX = dir * rnd(260, 520) * power
                    mouseVY = rnd(420, 680) * power
                    mouseSpin = dir * rnd(500, 1100)
                    mouseLift = Math.max(mouseLift, 2)
                    setMouse("flung")
                }

                function stepCat(dt) {
                    catT += dt
                    const mx = mouseX
                    switch (catMode) {
                    case "watch": {
                        catLift = 0
                        if (Math.abs(mx - catCentre()) > 20) catDir = mx > catCentre() ? 1 : -1
                        if (catT < catDur || mouseMode === "flung") break
                        if (rounds >= roundsToNap && mouseMode === "still") { setCat("sleep", rnd(22, 40)); break }
                        setCat("chase")
                        break
                    }
                    case "chase": {
                        const gap = mx - catPaw()
                        catDir = mx > catCentre() ? 1 : -1
                        const running = mouseMode === "run"
                        const speed = running ? 150 : 70                   // trot after it, or creep up
                        const reach = running ? 230 : 190
                        if (Math.abs(gap) < reach && mouseMode !== "flung" && mouseLift < 4) {
                            // a stalked mouse gets a long, wiggly crouch; a running one a quick one
                            setCat("crouch", running ? rnd(0.2, 0.4) : rnd(0.6, 1.1))
                            break
                        }
                        const step = speed * dt
                        catX += catDir * step
                        walkDist += step
                        catX = Math.max(lo - 20, Math.min(width - root.catW - lo + 20, catX))
                        break
                    }
                    case "crouch": {
                        catLift = 0
                        catDir = mx > catCentre() ? 1 : -1
                        const running = mouseMode === "run"
                        if (mouseMode === "flung" || Math.abs(mx - catPaw()) > (running ? 330 : 260)) { setCat("chase"); break }
                        if (catT < catDur) break
                        // aim where the mouse will be when we land
                        const lead = running ? mouseDir * mouseSpeed * 0.45 : 0
                        const target = Math.max(lo, Math.min(hi, mx + lead))
                        hopFrom = catX
                        hopTo = target - (catDir > 0 ? pawX : root.catW - pawX)
                        hopTo = Math.max(lo - 20, Math.min(width - root.catW - lo + 20, hopTo))
                        setCat("pounce", running ? 0.5 : 0.6)
                        break
                    }
                    case "pounce": {
                        const p = Math.min(1, catT / catDur)
                        const e = 1 - Math.pow(1 - p, 2)                    // ease out
                        catX = hopFrom + (hopTo - hopFrom) * e
                        catLift = 4 * 90 * p * (1 - p)
                        if (p < 1) break
                        catLift = 0
                        if (Math.abs(mouseX - catPaw()) < 60 && mouseLift < 12) {
                            mouseX = catPaw() + catDir * 6
                            mouseLift = 0
                            mouseRot = 0
                            setMouse("pinned")
                            setCat("pin", rnd(0.7, 1.8))
                        } else {
                            setCat("watch", rnd(0.4, 0.9))              // missed: regroup
                        }
                        break
                    }
                    case "pin": {
                        // a couple of little kneading hops while it holds the mouse down
                        catLift = catT > catDur - 0.25 ? 10 * Math.sin((catDur - catT) / 0.25 * Math.PI) : 0
                        if (catT < catDur) break
                        catLift = 0
                        fling(Math.random() < 0.25 ? 1.35 : 1)            // sometimes a big swat
                        rounds++
                        setCat("watch", rnd(0.6, 1.6))
                        break
                    }
                    case "sleep": {
                        catLift = 0
                        if (catT < catDur) break
                        // the mouse twitches and wakes it
                        mouseVX = 0; mouseVY = 260; mouseSpin = 0
                        setMouse("flung")
                        rounds = 0
                        roundsToNap = 4 + Math.floor(Math.random() * 4)
                        setCat("watch", rnd(1.2, 2.2))
                        break
                    }
                    }
                }

                function stepMouse(dt) {
                    mouseT += dt
                    const half = mouseW / 2
                    switch (mouseMode) {
                    case "still":
                        if (catMode === "sleep" || catMode === "pounce" || catMode === "pin") break
                        if (mouseT < mouseDur) break
                        // wind-up toy: scoot off, mostly away from the cat
                        mouseDir = Math.random() < 0.75 ? (mouseX > catCentre() ? 1 : -1) : (Math.random() < 0.5 ? 1 : -1)
                        if (mouseX < lo + half + 40) mouseDir = 1
                        if (mouseX > hi - half - 40) mouseDir = -1
                        mouseSpeed = rnd(170, 300)
                        setMouse("run", rnd(1.0, 2.6))
                        break
                    case "run": {
                        const left = mouseDur - mouseT
                        const v = mouseSpeed * Math.min(1, left / 0.5)      // spring runs down
                        mouseX += mouseDir * v * dt
                        mouseDist += v * dt
                        if (mouseX < lo + half) { mouseX = lo + half; mouseDir = 1 }
                        if (mouseX > hi - half) { mouseX = hi - half; mouseDir = -1 }
                        if (left <= 0) setMouse("still", rnd(0.6, 2.2))
                        break
                    }
                    case "flung": {
                        mouseVY -= 1700 * dt
                        mouseLift += mouseVY * dt
                        mouseX += mouseVX * dt
                        mouseRot += mouseSpin * dt
                        if (mouseX < lo + half) { mouseX = lo + half; mouseVX = Math.abs(mouseVX) * 0.6; mouseSpin = -mouseSpin }
                        if (mouseX > hi - half) { mouseX = hi - half; mouseVX = -Math.abs(mouseVX) * 0.6; mouseSpin = -mouseSpin }
                        if (mouseLift <= 0 && mouseVY < 0) {
                            mouseLift = 0
                            if (mouseVY < -220) {                          // bounce
                                mouseVY = -mouseVY * 0.38
                                mouseVX *= 0.6
                                mouseSpin *= 0.5
                            } else {                                       // settle the right way up
                                mouseVX = 0; mouseVY = 0; mouseSpin = 0
                                mouseRot = 0
                                mouseDir = Math.random() < 0.5 ? 1 : -1
                                setMouse("still", rnd(0.8, 2.0))
                            }
                        }
                        break
                    }
                    case "pinned":
                        break                                              // until the cat lets go
                    }
                }

                FrameAnimation {
                    running: true
                    onTriggered: {
                        const dt = Math.min(frameTime, 0.05)
                        play.stepMouse(dt)
                        play.stepCat(dt)
                    }
                }

                Connections {
                    target: root
                    function onForceModeChanged() {
                        if (root.forceMode === "sleep") play.setCat("sleep", 30)
                        else if (root.forceMode === "play") { play.setMouse("still", 0); play.setCat("chase") }
                    }
                }

                function tailFrame(step) { return [0, 1, 2, 3, 2, 1][step % 6] }

                readonly property string catSprite: {
                    switch (catMode) {
                    case "chase":  return "walk" + (Math.floor(walkDist / root.stride) % 4)
                    case "crouch": return "walk0"
                    case "pounce": return catT < catDur * 0.5 ? "walk1" : "walk3"
                    case "pin":    return "walk0"
                    case "sleep":  return "sleep" + (Math.floor(catT / 1.5) % 2)
                    default:       return "sit" + tailFrame(Math.floor(catT * 4))
                    }
                }

                // the mouse (drawn behind the cat, so a pinning paw covers it)
                Image {
                    id: toy
                    // New Year: a red envelope; Dragon Boat: a zongzi; else the wind-up mouse
                    readonly property string stand: ({ newyear: "holiday/envelope", dragonboat: "holiday/zongzi" })[root.theme] || ""
                    source: Qt.resolvedUrl(stand !== "" ? "sprites/" + stand + ".png"
                                           : "sprites/mouse" + (play.mouseMode === "run" ? Math.floor(play.mouseDist / 10) % 2 : 0) + ".png")
                    smooth: false
                    width: play.mouseW
                    height: play.mouseH
                    x: Math.round(play.mouseX - width / 2)
                    y: Math.round(play.floorY - height - play.mouseLift
                                  + (play.mouseMode === "run" ? (Math.floor(play.mouseDist / 10) % 2) * -root.px : 0))
                    transform: [
                        Scale { origin.x: play.mouseW / 2; xScale: play.mouseDir },
                        Rotation { origin.x: play.mouseW / 2; origin.y: play.mouseH / 2; angle: play.mouseRot }
                    ]

                    Image {                                     // its own little Santa hat (9x6 sprite)
                        visible: root.xmas
                        source: Qt.resolvedUrl("sprites/mousehat.png")
                        smooth: false
                        width: 9 * root.px
                        height: 6 * root.px
                        x: 7 * root.px
                        y: -2 * root.px
                    }
                }

                Item {
                    id: cat
                    width: root.catW
                    height: root.catW
                    x: Math.round(play.catX)
                    y: Math.round(play.floorY - height - play.catLift)

                    Image {
                        id: catImg
                        width: parent.width
                        height: parent.height
                        source: Qt.resolvedUrl(root.coatDir + play.catSprite + ".png")
                        smooth: false
                        mipmap: false
                        // crouch: low to the ground, back end wiggling; land: a little squash
                        readonly property bool crouching: play.catMode === "crouch"
                        readonly property bool landing: play.catMode === "pin" && play.catT < 0.12
                        x: crouching ? Math.round(Math.sin(play.catT * 38) * root.px * 0.75) : 0
                        transform: Scale {
                            origin.x: root.catW / 2
                            origin.y: root.catW
                            xScale: play.catDir * (catImg.landing ? 1.06 : 1)
                            yScale: catImg.crouching ? 0.84 : (catImg.landing ? 0.92 : 1)
                        }

                        // Holiday hat (22x13 sprite: Santa, New Year cap, pomelo peel, witch, heart
                        // headband); the brim sits on the top of the head
                        Image {
                            readonly property string hat: ({ christmas: "hat", newyear: "holiday/cap", midautumn: "holiday/pomelo",
                                                             halloween: "holiday/witch", valentine: "holiday/heartband" })[root.theme] || ""
                            visible: hat !== ""
                            source: hat !== "" ? Qt.resolvedUrl("sprites/" + hat + ".png") : ""
                            smooth: false
                            readonly property var head: {               // [left, top] of the head, sprite px
                                const s = play.catSprite
                                if (s.startsWith("sit")) return [27, 4]
                                if (s === "walk2" || s === "walk3") return [26, 12]
                                if (s.startsWith("walk")) return [27, 12]
                                return [25, 29]                             // sleep
                            }
                            width: 22 * root.px
                            height: 13 * root.px
                            x: (head[0] - 5) * root.px
                            y: (head[1] - 10) * root.px
                        }
                    }

                    // Zzz while napping: three z's on one clock, a third of a cycle apart
                    property real zClock: 0
                    NumberAnimation on zClock {
                        running: play.catMode === "sleep"
                        from: 0; to: 1
                        duration: 3600
                        loops: Animation.Infinite
                    }
                    Repeater {
                        model: 3
                        Image {
                            required property int index
                            readonly property real t: (cat.zClock + index / 3) % 1
                            source: Qt.resolvedUrl("sprites/z.png")
                            smooth: false
                            width: root.px * 4 * (0.8 + t * 0.7)
                            height: width
                            visible: play.catMode === "sleep"
                            x: (play.catDir > 0 ? cat.width * 0.7 : cat.width * 0.3 - width) + play.catDir * t * 36
                            y: cat.height * 0.4 - t * 100
                            opacity: t < 0.15 ? t / 0.15 : (1 - t) / 0.85
                        }
                    }
                }
            }

            // near snow, in front of the cat
            ParticleSystem {
                anchors.fill: parent
                running: root.xmas
                opacity: shade.opacity / 0.98
                ImageParticle {
                    source: Qt.resolvedUrl("sprites/flake.png")
                    color: "#f4f8ff"
                    alpha: 0.85
                    entryEffect: ImageParticle.None
                }
                Emitter {
                    y: -20
                    width: parent.width
                    height: 1
                    emitRate: parent.width / 45 * 67 / (win.height + 20)    // about width/45 flakes
                    lifeSpan: (win.height + 20) / 45 * 1000
                    startTime: 60000
                    size: root.px * 2
                    velocity: AngleDirection { angle: 90; magnitude: 67; magnitudeVariation: 22 }
                }
                Wander { xVariance: 30; pace: 20 }
            }
        }
    }
}
