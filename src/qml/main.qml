// Dolphin Photo Peek – Oberfläche (Qt 6 / QML). Daten kommen als JSON vom Skript dolphin-photo-peek.
// Texte sind deutsch im Code; t() übersetzt sie, wenn die Systemsprache nicht Deutsch ist.
import QtQuick
import QtCore
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami

ApplicationWindow {
    id: win
    width: merker.breite
    height: merker.hoehe
    minimumWidth: 940
    minimumHeight: 600
    visible: true
    color: farbe.grund
    title: foto ? "Photo Peek — " + foto.name : "Photo Peek"

    // ── Farben (Anthrazit + Rot) ─────────────────────────────────────────────
    QtObject {
        id: farbe
        readonly property color grund: "#121212"
        readonly property color panel: "#181818"
        readonly property color karte: "#202020"
        readonly property color karteHell: "#282828"
        readonly property color linie: "#2f2f2f"
        readonly property color text: "#ededed"
        readonly property color leise: "#8c8c8c"
        readonly property color sehrLeise: "#5c5c5c"
        readonly property color akzent: "#e2231a"
        readonly property color akzentWeich: "#33e2231a"
    }

    // ── Fenstergröße vom letzten Mal (~/.config/dolphin-photo-peek.conf) ────
    Settings {
        id: merker
        location: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/dolphin-photo-peek.conf"
        category: "Fenster"
        property int breite: 1180
        property int hoehe: 760
        property bool maximiert: false
    }
    function merkeGroesse() {
        merker.maximiert = win.visibility === Window.Maximized
        if (!merker.maximiert && win.visibility !== Window.FullScreen) {
            merker.breite = win.width
            merker.hoehe = win.height
        }
        merker.sync()
    }
    function beenden() { merkeGroesse(); Qt.quit() }
    onClosing: merkeGroesse()

    // ── Sprache ─────────────────────────────────────────────────────────────
    property string sprache: "de"      // kommt aus index.json (Systemsprache)
    readonly property var englisch: ({
        "In die Zwischenablage kopiert": "Copied to clipboard",
        "  ·  lädt volle Auflösung …": "  ·  loading full resolution …",
        "Keine Vorschau verfügbar": "No preview available",
        "Histogramm": "Histogram",
        "Tiefen": "Shadows",
        "Lichter": "Highlights",
        "(kein Aufnahmedatum – Änderungsdatum der Datei)": "(no capture date – file modification date)",
        "Objektiv": "Lens",
        "Keine Aufnahmedaten": "No capture data",
        "Diese Datei enthält keine EXIF-Daten zu Kamera oder Belichtung – etwa weil sie exportiert, bearbeitet oder heruntergeladen wurde.":
            "This file contains no EXIF data about camera or exposure – for example because it was exported, edited or downloaded.",
        "Belichtungskorrektur": "Exposure compensation",
        "Aufnahme": "Capture",
        "Aufnahmeort": "Location",
        "Ort": "Place",
        "Koordinaten": "Coordinates",
        "Höhe": "Altitude",
        "Im Browser öffnen": "Open in browser",
        "Datei": "File",
        "Ordner": "Folder",
        "Fehler beim Auslesen: ": "Could not read file: ",
        "Alle Metadaten": "All metadata",
        "Kopieren": "Copy",
        "Schließen": "Close",
        " Einträge": " entries",
        "Suchen … (z. B. Objektiv, Fokus, GPS)": "Search … (e.g. lens, focus, GPS)",
        "Zurück zum Aufnahmeort": "Back to capture location"
    })
    function t(text) { return sprache === "de" ? text : (englisch[text] !== undefined ? englisch[text] : text) }
    function dezimal(x) { return sprache === "de" ? String(x).replace(".", ",") : String(x) }

    // ── Daten ───────────────────────────────────────────────────────────────
    readonly property string ordner: Qt.application.arguments[Qt.application.arguments.length - 1]
    property var index: null
    property int cur: 0
    property var foto: null
    property int fotoNr: -1          // Index des gerade angezeigten Fotos (cur kann schon weiter sein)
    property bool wartet: false
    // Überblenden: zwei Bildebenen (A/B), die neue wird erst sichtbar, wenn sie geladen ist
    property string quelleA: ""
    property string quelleB: ""
    property bool aktivA: true
    property string gewuenscht: ""     // Bild, das gerade angezeigt werden soll
    onFotoChanged: {
        var neu = foto && foto.vorschau ? "file://" + foto.vorschau : ""
        if (neu !== (aktivA ? quelleA : quelleB)) {          // sonst ist es schon sichtbar
            if (aktivA) quelleB = neu; else quelleA = neu
            if (neu === "") aktivA = !aktivA
        }
        gewuenscht = neu      // danach: löst pruefe() aus, auch wenn die Ebene schon fertig geladen war
    }
    property bool alleOffen: Qt.application.arguments.indexOf("--alle") >= 0
    property int anzahl: index ? index.anzahl : 1

    function lies(pfad, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState === XMLHttpRequest.DONE) {
                var d = null
                if (x.responseText) { try { d = JSON.parse(x.responseText) } catch (e) { d = null } }
                cb(d)
            }
        }
        x.open("GET", "file://" + pfad)
        x.send()
    }
    function lade() {
        var ziel = cur
        lies(ordner + "/" + ziel + ".json", function(d) {
            if (ziel !== cur) return
            if (d) { fotoNr = ziel; foto = d; wartet = false; filterAlle() } else nochmal.restart()
        })
    }
    // meldet dem Skript, welches Bild gerade gezeigt wird (es bereitet dann dieses + Nachbarn auf)
    function wuensche(i) {
        var x = new XMLHttpRequest()
        x.open("PUT", "file://" + ordner + "/wunsch")
        x.send(String(i))
    }
    // ── Zoom ───────────────────────────────────────────────────────────────
    property real zoom: 1          // 1 = eingepasst
    property real panX: 0
    property real panY: 0
    property string vollPfad: ""   // volle Auflösung, erst beim ersten Zoomen angefordert
    property int vollFuer: -1
    function zoomZuruck() { zoom = 1; panX = 0; panY = 0 }
    function zoomeUm(faktor, mx, my, w, h) {
        var neu = Math.max(1, Math.min(16, zoom * faktor))
        panX = mx - (mx - panX) * neu / zoom
        panY = my - (my - panY) * neu / zoom
        zoom = neu
        begrenze(w, h)
        if (zoom > 1.001) volleAufloesung()
    }
    function begrenze(w, h) {
        panX = Math.min(0, Math.max(w - w * zoom, panX))
        panY = Math.min(0, Math.max(h - h * zoom, panY))
    }
    function volleAufloesung() {
        if (vollFuer === fotoNr || !foto || fotoNr < 0) return
        vollFuer = fotoNr
        vollPfad = ""
        var x = new XMLHttpRequest()
        x.open("PUT", "file://" + ordner + "/voll")
        x.send(String(fotoNr))
        vollWarte.restart()
    }
    Timer {
        id: vollWarte; interval: 150; repeat: true
        onTriggered: {
            var ziel = vollFuer
            lies(ordner + "/" + ziel + "_voll.json", function(d) {
                if (ziel !== vollFuer || !d) return
                vollWarte.stop()
                vollPfad = d.pfad
            })
        }
    }
    function gehe(n) {
        if (anzahl < 2) return
        cur = (n + anzahl) % anzahl
        wuensche(cur)
        zoomZuruck()
        vollFuer = -1; vollPfad = ""; vollWarte.stop()
        wartet = true            // altes Foto bleibt stehen, bis das neue fertig ist
        lade()
    }
    Timer { id: nochmal; interval: 120; onTriggered: win.lade() }
    Component.onCompleted: {
        if (merker.maximiert) win.showMaximized()
        lies(ordner + "/index.json", start)
    }
    function start(d) {
        index = d
        sprache = d && d.sprache ? d.sprache : "de"
        // Karte erst jetzt mit Sprache anlegen (Ortsname vom Geocoder in der richtigen Sprache)
        kartenLader.setSource("MapView.qml", { sprache: sprache, zurueckText: t("Zurück zum Aufnahmeort") })
        cur = (d && d.start) ? d.start : 0
        lade()
    }

    // ── Tastatur ────────────────────────────────────────────────────────────
    Shortcut { sequences: ["Esc"]; onActivated: alleOffen ? alleOffen = false : beenden() }
    Shortcut { sequences: ["Space"]; onActivated: beenden() }      // wie am Mac: Leertaste schließt wieder
    Shortcut { sequences: ["Right"]; onActivated: gehe(cur + 1) }
    Shortcut { sequences: ["0"]; onActivated: zoomZuruck() }
    Shortcut { sequences: ["Left", "Backspace"]; onActivated: gehe(cur - 1) }
    Shortcut { sequences: [StandardKey.Copy]; onActivated: kopiere() }
    Shortcut { sequences: [StandardKey.Find, "I"]; onActivated: { alleOffen = true; suche.forceActiveFocus() } }

    TextEdit { id: zwischenablage; visible: false }
    function kopiere() {
        if (!foto) return
        zwischenablage.text = foto.kopiertext
        zwischenablage.selectAll(); zwischenablage.copy()
        toast.zeige(t("In die Zwischenablage kopiert"))
    }

    // ── Wiederverwendbare Bausteine ─────────────────────────────────────────
    component Abschnitt: Text {
        color: farbe.leise
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 1.6
        font.capitalization: Font.AllUppercase
    }

    component Knopf: AbstractButton {
        id: k
        property string symbol: ""
        property bool primaer: false
        implicitHeight: 34
        implicitWidth: zeile.implicitWidth + 26
        hoverEnabled: true
        background: Rectangle {
            radius: 8
            color: k.primaer ? (k.down ? Qt.darker(farbe.akzent, 1.2) : k.hovered ? Qt.lighter(farbe.akzent, 1.12) : farbe.akzent)
                             : (k.down ? "#3a3a3a" : k.hovered ? "#323232" : farbe.karteHell)
            border.color: k.primaer ? "transparent" : farbe.linie
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        contentItem: Item {
            RowLayout {
                id: zeile
                anchors.centerIn: parent
                spacing: 7
                Kirigami.Icon {
                    visible: k.symbol !== ""
                    source: k.symbol
                    Layout.preferredWidth: 16; Layout.preferredHeight: 16
                    color: farbe.text
                    isMask: true
                }
                Text { text: k.text; color: farbe.text; font.pixelSize: 13; font.weight: Font.Medium }
            }
        }
    }

    component Kachel: Rectangle {
        id: kachel
        property var d
        radius: 14
        color: farbe.karte
        border.color: farbe.linie
        implicitHeight: 104
        Rectangle {          // feiner Akzentstrich oben
            anchors { top: parent.top; left: parent.left; leftMargin: 16; topMargin: 0 }
            width: 26; height: 3; radius: 1.5
            color: farbe.akzent
        }
        ColumnLayout {
            anchors { fill: parent; leftMargin: 16; rightMargin: 14; topMargin: 15; bottomMargin: 12 }
            spacing: 2
            RowLayout {
                spacing: 6
                Kirigami.Icon {
                    source: kachel.d ? kachel.d.icon : ""
                    Layout.preferredWidth: 14; Layout.preferredHeight: 14
                    color: farbe.leise; isMask: true
                }
                Abschnitt { text: kachel.d ? kachel.d.titel : "" }
            }
            Item { Layout.fillHeight: true }
            Text {
                text: kachel.d ? kachel.d.wert : ""
                color: farbe.text
                font.pixelSize: 30
                font.weight: Font.Light
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 18
                Layout.fillWidth: true
            }
            Text {
                text: kachel.d && kachel.d.sub ? kachel.d.sub : " "
                color: farbe.leise
                font.pixelSize: 12
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }

    component InfoZeile: RowLayout {
        property string k
        property string v
        spacing: 14
        Text {
            text: parent.k
            color: farbe.leise
            font.pixelSize: 13
            Layout.preferredWidth: 104
            Layout.alignment: Qt.AlignTop
        }
        Text {
            text: parent.v
            color: farbe.text
            font.pixelSize: 13
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    component Karte: Rectangle {
        default property alias inhalt: spalte.data
        property string titel
        radius: 14
        color: farbe.karte
        border.color: farbe.linie
        implicitHeight: spalte.implicitHeight + 32
        ColumnLayout {
            id: spalte
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 10
            Abschnitt { text: titel; Layout.bottomMargin: 2 }
        }
    }

    // ── Hauptlayout ─────────────────────────────────────────────────────────
    ListModel { id: alleModell }
    function filterAlle() {
        alleModell.clear()
        if (!foto || !foto.alle) return
        var q = suche.text.toLowerCase()
        for (var i = 0; i < foto.alle.length; i++) {
            var e = foto.alle[i]
            if (q === "" || e.k.toLowerCase().indexOf(q) >= 0 || e.v.toLowerCase().indexOf(q) >= 0 || e.g.toLowerCase().indexOf(q) >= 0)
                alleModell.append(e)
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ── Links: Bild + Histogramm ────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            // unscharfer, abgedunkelter Bildhintergrund
            Repeater {
                model: 2       // Ebene A und B, weich überblendet
                delegate: Item {
                    id: hgEbene
                    required property int index
                    readonly property bool istA: index === 0
                    anchors.fill: parent
                    Image {
                        id: hintergrund
                        anchors.fill: parent
                        source: hgEbene.istA ? win.quelleA : win.quelleB
                        sourceSize.width: 320
                        fillMode: Image.PreserveAspectCrop
                        visible: false
                        asynchronous: true
                    }
                    MultiEffect {
                        anchors.fill: parent
                        source: hintergrund
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 64
                        brightness: -0.22
                        saturation: 0.15
                        opacity: hintergrund.status === Image.Ready && win.aktivA === hgEbene.istA ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.InOutQuad } }
                    }
                }
            }
            Rectangle {   // Vignette nach rechts zum Panel
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#10121212" }
                    GradientStop { position: 1.0; color: "#90121212" }
                }
            }

            ColumnLayout {
                anchors { fill: parent; margins: 28 }
                spacing: 18

                // Bildbereich
                Item {
                    id: bildflaeche
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    property real seiten: foto ? foto.vw / foto.vh : 1.5
                    Behavior on seiten { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                    Item {
                        id: rahmen
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height * bildflaeche.seiten)
                        height: width / bildflaeche.seiten

                        Rectangle {   // weicher Schatten
                            anchors.fill: parent
                            anchors.margins: -1
                            radius: 16
                            color: "transparent"
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                shadowEnabled: true
                                shadowBlur: 1.0
                                shadowColor: "#c0000000"
                                shadowVerticalOffset: 10
                            }
                            Rectangle { anchors.fill: parent; radius: 16; color: "#101010" }
                        }

                        Rectangle {
                            id: maske
                            anchors.fill: parent
                            radius: 14
                            visible: false
                            layer.enabled: true
                        }
                        Repeater {
                            model: 2       // Ebene A und B: neues Bild blendet über das alte
                            delegate: Item {
                                id: ebene
                                required property int index
                                readonly property bool istA: index === 0
                                anchors.fill: parent
                                Image {
                                    id: bild
                                    anchors.fill: parent
                                    source: ebene.istA ? win.quelleA : win.quelleB
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                    mipmap: true
                                    visible: false
                                    // erst umschalten, wenn das neue Bild wirklich fertig ist
                                    // nur einblenden, wenn dieses Bild noch gewünscht ist – sonst würde nach schnellem
                                    // Hin- und Herblättern ein verspätet geladenes Nachbarbild das aktuelle verdrängen
                                    function pruefe() {
                                        if (status === Image.Ready && source != "" && String(source) === win.gewuenscht
                                                && win.aktivA !== ebene.istA)
                                            win.aktivA = ebene.istA
                                    }
                                    onStatusChanged: pruefe()
                                    Connections { target: win; function onGewuenschtChanged() { bild.pruefe() } }
                                    onSourceChanged: pruefe()   // aus dem Cache kommt kein Statuswechsel
                                }
                                MultiEffect {
                                    anchors.fill: parent
                                    source: bild
                                    maskEnabled: true
                                    maskSource: maske
                                    opacity: bild.status === Image.Ready && win.aktivA === ebene.istA && win.zoom <= 1.001 ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }
                                }
                            }
                        }

                        // Zoom-Ebene: erst die schnelle Vorschau, scharf ausgetauscht sobald die
                        // volle Auflösung da ist (nur wenn wirklich gezoomt wird)
                        Item {
                            id: zoomEbene
                            anchors.fill: parent
                            clip: true
                            visible: win.zoom > 1.001
                            Image {
                                id: zoomVorschau
                                x: win.panX; y: win.panY
                                width: rahmen.width * win.zoom; height: rahmen.height * win.zoom
                                source: zoomEbene.visible && foto && foto.vorschau ? "file://" + foto.vorschau : ""
                                fillMode: Image.PreserveAspectFit
                                smooth: true; mipmap: true
                                visible: zoomVoll.status !== Image.Ready
                            }
                            Image {
                                id: zoomVoll
                                x: win.panX; y: win.panY
                                width: rahmen.width * win.zoom; height: rahmen.height * win.zoom
                                source: win.vollPfad !== "" ? "file://" + win.vollPfad : ""
                                fillMode: Image.PreserveAspectFit
                                autoTransform: true
                                asynchronous: true
                                smooth: true; mipmap: true
                            }
                        }
                        Rectangle {   // Hinweis: volle Auflösung lädt / Zoomstufe
                            visible: win.zoom > 1.001
                            anchors { right: parent.right; top: parent.top; margins: 12 }
                            width: zoomText.implicitWidth + 20; height: 24; radius: 12
                            color: "#99000000"; border.color: "#26ffffff"
                            Text {
                                id: zoomText
                                anchors.centerIn: parent
                                color: "white"; font.pixelSize: 11
                                text: Math.round(win.zoom * 100) + " %" +
                                      (zoomVoll.status === Image.Ready ? "" : t("  ·  lädt volle Auflösung …"))
                            }
                        }
                        MouseArea {   // Mausrad = Zoom zum Zeiger, Ziehen = verschieben, Doppelklick = umschalten
                            id: zoomMaus
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton
                            cursorShape: win.zoom > 1.001 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                            property real lx: 0
                            property real ly: 0
                            onPressed: (m) => { lx = m.x; ly = m.y }
                            onPositionChanged: (m) => {
                                if (!pressed || win.zoom <= 1.001) return
                                win.panX += m.x - lx; win.panY += m.y - ly
                                lx = m.x; ly = m.y
                                win.begrenze(width, height)
                            }
                            onDoubleClicked: (m) => {
                                if (win.zoom > 1.001) win.zoomZuruck()
                                else win.zoomeUm(3, m.x, m.y, width, height)
                            }
                            onWheel: (w) => {
                                var d = w.angleDelta.y !== 0 ? w.angleDelta.y : w.pixelDelta.y
                                win.zoomeUm(Math.pow(1.0018, d), w.x, w.y, width, height)
                            }
                        }
                        Rectangle {   // feiner Rand
                            anchors.fill: parent
                            radius: 14
                            color: "transparent"
                            border.color: "#26ffffff"
                        }

                        BusyIndicator {
                            anchors.centerIn: parent
                            running: !foto || langsam.laeuft
                            Timer {     // erst nach 350 ms zeigen, sonst blitzt er bei jedem Wechsel
                                id: langsam
                                property bool laeuft: false
                                interval: 350
                                running: win.wartet
                                onTriggered: laeuft = true
                            }
                            Connections { target: win; function onWartetChanged() { if (!win.wartet) langsam.laeuft = false } }
                            visible: running
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: foto !== null && !foto.vorschau
                            text: t("Keine Vorschau verfügbar")
                            color: farbe.leise
                            font.pixelSize: 14
                        }
                    }

                    // Navigation bei mehreren Bildern
                    Repeater {
                        model: anzahl > 1 ? [-1, 1] : []
                        delegate: AbstractButton {
                            id: pfeil
                            required property int modelData
                            anchors.verticalCenter: parent.verticalCenter
                            x: modelData < 0 ? rahmen.x + 14 : rahmen.x + rahmen.width - width - 14
                            width: 44; height: 44
                            hoverEnabled: true
                            opacity: hovered || bildMaus.containsMouse ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                            onClicked: gehe(cur + modelData)
                            background: Rectangle {
                                radius: 22
                                color: pfeil.down ? "#cc000000" : pfeil.hovered ? "#b3000000" : "#80000000"
                                border.color: "#33ffffff"
                            }
                            contentItem: Kirigami.Icon {
                                source: pfeil.modelData < 0 ? "go-previous" : "go-next"
                                color: "white"; isMask: true
                                width: 20; height: 20
                            }
                        }
                    }
                    MouseArea {
                        id: bildMaus
                        anchors.fill: rahmen
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        z: -1
                    }
                    Rectangle {   // Zähler „3 / 12“
                        visible: anzahl > 1
                        anchors { horizontalCenter: rahmen.horizontalCenter; bottom: rahmen.bottom; bottomMargin: 14 }
                        width: zaehler.implicitWidth + 22; height: 26; radius: 13
                        color: "#99000000"
                        border.color: "#26ffffff"
                        Text {
                            id: zaehler
                            anchors.centerIn: parent
                            text: (cur + 1) + "  /  " + anzahl
                            color: "white"; font.pixelSize: 12; font.weight: Font.Medium
                        }
                    }
                }

                // Histogramm
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 150
                    radius: 14
                    color: "#cc181818"
                    border.color: farbe.linie

                    ColumnLayout {
                        anchors { fill: parent; margins: 14 }
                        spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            Abschnitt { text: t("Histogramm") }
                            Item { Layout.fillWidth: true }
                            Repeater {
                                model: foto && foto.histo ? [
                                    { t: t("Tiefen"), w: foto.histo.tiefen, c: "#5fa8ff" },
                                    { t: t("Lichter"), w: foto.histo.lichter, c: farbe.akzent } ] : []
                                delegate: RowLayout {
                                    required property var modelData
                                    spacing: 5
                                    Layout.leftMargin: 12
                                    Rectangle { width: 7; height: 7; radius: 3.5; color: modelData.c
                                                opacity: modelData.w >= 0.5 ? 1 : 0.35 }
                                    Text {
                                        text: modelData.t + " " + dezimal(modelData.w) + " %"
                                        color: modelData.w >= 0.5 ? farbe.text : farbe.leise
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                        Canvas {
                            id: histo
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            property var h: foto ? foto.histo : null
                            onHChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                var c = getContext("2d")
                                c.reset()
                                var w = width, ht = height
                                // Rasterlinien (Zonen)
                                c.strokeStyle = "rgba(255,255,255,0.06)"
                                c.lineWidth = 1
                                for (var z = 1; z < 4; z++) {
                                    var x0 = Math.round(w * z / 4) + 0.5
                                    c.beginPath(); c.moveTo(x0, 0); c.lineTo(x0, ht); c.stroke()
                                }
                                if (!h) return
                                function flaeche(arr, farbeStr) {
                                    var n = arr.length
                                    c.beginPath()
                                    c.moveTo(0, ht)
                                    for (var i = 0; i < n; i++)
                                        c.lineTo(i / (n - 1) * w, ht - arr[i] * (ht - 2))
                                    c.lineTo(w, ht)
                                    c.closePath()
                                    c.fillStyle = farbeStr
                                    c.fill()
                                }
                                c.globalCompositeOperation = "lighter"
                                flaeche(h.r, "rgba(235,60,55,0.40)")
                                flaeche(h.g, "rgba(60,190,100,0.36)")
                                flaeche(h.b, "rgba(70,120,255,0.42)")
                                c.globalCompositeOperation = "source-over"
                                // Helligkeit als Linie
                                c.beginPath()
                                for (var j = 0; j < h.l.length; j++) {
                                    var xx = j / (h.l.length - 1) * w, yy = ht - h.l[j] * (ht - 2)
                                    if (j === 0) c.moveTo(xx, yy); else c.lineTo(xx, yy)
                                }
                                c.strokeStyle = "rgba(255,255,255,0.85)"
                                c.lineWidth = 1.4
                                c.stroke()
                            }
                        }
                    }
                }
            }
        }

        // ── Rechts: Daten-Panel ─────────────────────────────────────────────
        Rectangle {
            Layout.preferredWidth: Math.max(420, Math.min(500, win.width * 0.4))
            Layout.fillHeight: true
            color: farbe.panel

            Rectangle { width: 1; anchors { left: parent.left; top: parent.top; bottom: parent.bottom } color: farbe.linie }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                Flickable {
                    id: flick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: inhalt.implicitHeight + 56
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: inhalt
                        x: 28
                        y: 28
                        width: flick.width - 56
                        spacing: 16
                        opacity: foto ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }

                        // Kopf
                        ColumnLayout {
                            spacing: 4
                            Layout.fillWidth: true
                            Text {
                                text: foto ? foto.name : ""
                                color: farbe.text
                                font.pixelSize: 24
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                            Text {
                                visible: foto && foto.datum
                                text: foto ? foto.datum + "  ·  " + foto.uhrzeit : ""
                                color: farbe.leise
                                font.pixelSize: 14
                            }
                            Text {
                                visible: !!foto && foto.datumIstAufnahme === false
                                text: t("(kein Aufnahmedatum – Änderungsdatum der Datei)")
                                color: farbe.sehrLeise
                                font.pixelSize: 11
                            }
                            Row {
                                visible: foto && foto.bewertung > 0
                                spacing: 2
                                Layout.topMargin: 2
                                Repeater {
                                    model: 5
                                    Kirigami.Icon {
                                        required property int index
                                        source: "rating"
                                        width: 14; height: 14
                                        isMask: true
                                        color: foto && index < foto.bewertung ? "#ffc23d" : "#3a3a3a"
                                    }
                                }
                            }
                        }

                        // Kamera + Objektiv
                        Rectangle {
                            Layout.fillWidth: true
                            visible: foto && (foto.marke || foto.objektiv)
                            implicitHeight: kameraSpalte.implicitHeight + 28
                            radius: 14
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "#2a1c1b" }
                                GradientStop { position: 1; color: farbe.karte }
                            }
                            border.color: farbe.linie
                            ColumnLayout {
                                id: kameraSpalte
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 }
                                spacing: 10
                                RowLayout {
                                    spacing: 12
                                    Rectangle {
                                        width: 36; height: 36; radius: 10
                                        color: farbe.akzentWeich
                                        Kirigami.Icon { anchors.centerIn: parent; source: "camera-photo"; width: 20; height: 20; isMask: true; color: "#ff6a62" }
                                    }
                                    ColumnLayout {
                                        spacing: 0
                                        Text { text: foto ? foto.marke + (foto.modellcode ? "  ·  " + foto.modellcode : "") : ""; color: farbe.leise; font.pixelSize: 11; font.letterSpacing: 0.5 }
                                        Text { text: foto ? (foto.modell || "–") : ""; color: farbe.text; font.pixelSize: 16; font.weight: Font.Medium }
                                    }
                                }
                                RowLayout {
                                    visible: foto && foto.objektiv
                                    spacing: 12
                                    Rectangle {
                                        width: 36; height: 36; radius: 10
                                        color: "#1affffff"
                                        Kirigami.Icon { anchors.centerIn: parent; source: "lensautofix-symbolic"; width: 18; height: 18; isMask: true; color: farbe.leise }
                                    }
                                    ColumnLayout {
                                        spacing: 0
                                        Layout.fillWidth: true
                                        Text { text: t("Objektiv"); color: farbe.leise; font.pixelSize: 11; font.letterSpacing: 0.5 }
                                        Text { text: foto ? foto.objektiv : ""; color: farbe.text; font.pixelSize: 14
                                               wrapMode: Text.Wrap; Layout.fillWidth: true }
                                    }
                                }
                            }
                        }

                        // Hinweis, wenn die Datei keine Aufnahmedaten enthält
                        Rectangle {
                            Layout.fillWidth: true
                            visible: foto !== null && foto.hatExif === false
                            implicitHeight: hinweis.implicitHeight + 36
                            radius: 14
                            color: farbe.karte
                            border.color: farbe.linie
                            RowLayout {
                                id: hinweis
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 18 }
                                spacing: 14
                                Kirigami.Icon { source: "documentinfo"; isMask: true; color: farbe.leise
                                                Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
                                ColumnLayout {
                                    spacing: 3
                                    Layout.fillWidth: true
                                    Text { text: t("Keine Aufnahmedaten"); color: farbe.text; font.pixelSize: 15; font.weight: Font.Medium }
                                    Text { text: t("Diese Datei enthält keine EXIF-Daten zu Kamera oder Belichtung – etwa weil sie exportiert, bearbeitet oder heruntergeladen wurde.")
                                           color: farbe.leise; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                }
                            }
                        }

                        // Belichtungs-Kacheln
                        GridLayout {
                            visible: !foto || foto.hatExif !== false
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 10
                            Repeater {
                                model: foto ? foto.kacheln : []
                                Kachel {
                                    required property var modelData
                                    d: modelData
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                }
                            }
                        }

                        // Belichtungskorrektur-Skala
                        Karte {
                            Layout.fillWidth: true
                            visible: foto && foto.korrektur !== null && foto.korrektur !== undefined
                            titel: t("Belichtungskorrektur")
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 46
                                readonly property real ev: foto && foto.korrektur !== null ? foto.korrektur : 0
                                readonly property real posX: (Math.max(-3, Math.min(3, ev)) + 3) / 6 * width
                                Repeater {
                                    model: 19   // -3 … +3 in Drittelstufen
                                    Rectangle {
                                        required property int index
                                        readonly property bool ganz: index % 3 === 0
                                        x: index / 18 * (parent.width - 1)
                                        y: ganz ? 4 : 8
                                        width: 1
                                        height: ganz ? 14 : 8
                                        color: ganz ? "#7a7a7a" : "#454545"
                                    }
                                }
                                Repeater {
                                    model: [-3, -2, -1, 0, 1, 2, 3]
                                    Text {
                                        required property int modelData
                                        x: (modelData + 3) / 6 * (parent.width - 1) - width / 2
                                        y: 24
                                        text: modelData > 0 ? "+" + modelData : modelData
                                        color: modelData === 0 ? farbe.text : farbe.sehrLeise
                                        font.pixelSize: 11
                                    }
                                }
                                Rectangle {   // Markierung
                                    x: parent.posX - width / 2
                                    y: 0
                                    width: 4; height: 22; radius: 2
                                    color: farbe.akzent
                                    Behavior on x { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                                }
                                Text {
                                    anchors.right: parent.right
                                    y: -26
                                    text: (parent.ev > 0 ? "+" : "") + dezimal(Math.round(parent.ev * 10) / 10) + " EV"
                                    color: farbe.text
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                }
                            }
                        }

                        Karte {
                            Layout.fillWidth: true
                            visible: foto && foto.aufnahme && foto.aufnahme.length > 0
                            titel: t("Aufnahme")
                            Repeater {
                                model: foto ? foto.aufnahme : []
                                InfoZeile { required property var modelData; k: modelData.k; v: modelData.v; Layout.fillWidth: true }
                            }
                        }

                        Karte {
                            Layout.fillWidth: true
                            visible: foto && foto.gps
                            titel: t("Aufnahmeort")
                            Loader {
                                id: kartenLader
                                Layout.fillWidth: true
                                Layout.preferredHeight: 230
                                Layout.bottomMargin: 4
                                // Karte ist optional: fehlt QtLocation/MapLibre, bleibt der Bereich einfach leer
                                active: foto !== null && !!foto.gps
                                visible: status === Loader.Ready
                                onLoaded: {
                                    item.lat = Qt.binding(function() { return foto && foto.gps ? foto.gps.lat : 0 })
                                    item.lon = Qt.binding(function() { return foto && foto.gps ? foto.gps.lon : 0 })
                                }
                            }
                            InfoZeile {
                                visible: kartenLader.item && kartenLader.item.ortsname !== ""
                                k: t("Ort"); v: kartenLader.item ? kartenLader.item.ortsname : ""; Layout.fillWidth: true
                            }
                            InfoZeile { k: t("Koordinaten"); v: foto && foto.gps ? foto.gps.text : ""; Layout.fillWidth: true }
                            InfoZeile { visible: !!(foto && foto.gps && foto.gps.hoehe); k: t("Höhe"); v: foto && foto.gps ? foto.gps.hoehe : ""; Layout.fillWidth: true }
                            Knopf {
                                text: t("Im Browser öffnen")
                                symbol: "map-flat"
                                Layout.topMargin: 4
                                onClicked: Qt.openUrlExternally("https://www.openstreetmap.org/?mlat=" + foto.gps.lat
                                                                + "&mlon=" + foto.gps.lon + "#map=16/" + foto.gps.lat + "/" + foto.gps.lon)
                            }
                        }

                        Karte {
                            Layout.fillWidth: true
                            visible: foto && foto.datei && foto.datei.length > 0
                            titel: t("Datei")
                            Repeater {
                                model: foto ? foto.datei : []
                                InfoZeile { required property var modelData; k: modelData.k; v: modelData.v; Layout.fillWidth: true }
                            }
                            InfoZeile { k: t("Ordner"); v: foto ? foto.ordner : ""; Layout.fillWidth: true }
                        }

                        Text {
                            visible: !!(foto && foto.fehler)
                            text: foto && foto.fehler ? t("Fehler beim Auslesen: ") + foto.fehler : ""
                            color: farbe.akzent
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }
                }

                // Fußleiste
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 62
                    color: farbe.panel
                    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: farbe.linie }
                    RowLayout {
                        anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                        spacing: 8
                        Knopf { text: t("Alle Metadaten"); symbol: "view-list-details"; onClicked: { alleOffen = true; suche.forceActiveFocus() } }
                        Knopf { text: t("Kopieren"); symbol: "edit-copy"; onClicked: kopiere() }
                        Item { Layout.fillWidth: true }
                        Knopf { text: t("Schließen"); primaer: true; onClicked: beenden() }
                    }
                }
            }
        }
    }

    // ── Overlay: alle Metadaten ─────────────────────────────────────────────

    Rectangle {
        anchors.fill: parent
        color: "#b3000000"
        opacity: alleOffen ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        MouseArea { anchors.fill: parent; onClicked: alleOffen = false }

        Rectangle {
            id: dialog
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, 860)
            height: parent.height - 80
            radius: 18
            color: farbe.panel
            border.color: farbe.linie
            scale: alleOffen ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }   // Klicks nicht durchreichen

            ColumnLayout {
                anchors { fill: parent; margins: 22 }
                spacing: 14
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 2
                        Text { text: t("Alle Metadaten"); color: farbe.text; font.pixelSize: 20; font.weight: Font.DemiBold }
                        Text { text: (foto ? foto.name : "") + "  ·  " + alleModell.count + t(" Einträge"); color: farbe.leise; font.pixelSize: 12 }
                    }
                    Item { Layout.fillWidth: true }
                    Knopf { text: t("Schließen"); onClicked: alleOffen = false }
                }
                TextField {
                    id: suche
                    Layout.fillWidth: true
                    placeholderText: t("Suchen … (z. B. Objektiv, Fokus, GPS)")
                    placeholderTextColor: farbe.sehrLeise
                    color: farbe.text
                    font.pixelSize: 14
                    leftPadding: 38
                    implicitHeight: 40
                    onTextChanged: filterAlle()
                    background: Rectangle {
                        radius: 10
                        color: farbe.karte
                        border.color: suche.activeFocus ? farbe.akzent : farbe.linie
                        Kirigami.Icon { source: "search"; isMask: true; color: farbe.leise; width: 16; height: 16
                                        anchors { left: parent.left; leftMargin: 13; verticalCenter: parent.verticalCenter } }
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: alleModell
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}
                    section.property: "g"
                    section.delegate: Item {
                        required property string section
                        width: ListView.view.width
                        height: 40
                        Abschnitt { anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 8 } text: parent.section; color: farbe.akzent }
                    }
                    delegate: Rectangle {
                        required property int index
                        required property string k
                        required property string v
                        width: ListView.view.width - 12
                        height: Math.max(30, wertText.implicitHeight + 12)
                        radius: 6
                        color: index % 2 ? "transparent" : "#0dffffff"
                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            spacing: 16
                            Text { text: k; color: farbe.leise; font.pixelSize: 13; Layout.preferredWidth: 260; elide: Text.ElideRight }
                            TextEdit {
                                id: wertText
                                text: v; color: farbe.text; font.pixelSize: 13
                                readOnly: true; selectByMouse: true
                                selectionColor: farbe.akzent
                                wrapMode: TextEdit.Wrap
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Toast ───────────────────────────────────────────────────────────────
    Rectangle {
        id: toast
        function zeige(t) { toastText.text = t; opacity = 1; toastTimer.restart() }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 80 }
        width: toastText.implicitWidth + 32; height: 36; radius: 18
        color: "#ee2a2a2a"; border.color: farbe.linie
        opacity: 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Text { id: toastText; anchors.centerIn: parent; color: farbe.text; font.pixelSize: 13 }
        Timer { id: toastTimer; interval: 1600; onTriggered: toast.opacity = 0 }
    }
}
