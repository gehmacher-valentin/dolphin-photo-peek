// Eingebettete Karte für den Aufnahmeort: Vektorkarte über das MapLibre-Plugin (Paket maplibre-native-qt),
// Stil „dark“ von OpenFreeMap (frei, ohne API-Schlüssel). Ortsname per Nominatim über das osm-Plugin.
// Wird nur geladen, wenn das Foto GPS-Daten hat – sonst keine Netzwerkzugriffe.
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtLocation
import QtPositioning
import QtCore
import org.kde.kirigami as Kirigami

Item {
    id: wurzel
    property real lat
    property real lon
    property string sprache: "de"
    property string zurueckText: "Zurück zum Aufnahmeort"
    property string ortsname: ""      // per Rückwärts-Geocoding (Nominatim) ermittelt
    readonly property var punkt: QtPositioning.coordinate(lat, lon)

    Plugin {
        id: vektor
        name: "maplibre"
        PluginParameter { name: "maplibre.map.styles"; value: "https://tiles.openfreemap.org/styles/dark" }
        PluginParameter {
            name: "maplibre.cache.directory"
            value: String(StandardPaths.writableLocation(StandardPaths.GenericCacheLocation)).replace("file://", "") + "/dolphin-photo-peek/maplibre.db"
        }
    }

    Plugin {   // nur für den Ortsnamen (Rückwärts-Geocoding)
        id: osm
        name: "osm"
        locales: wurzel.sprache === "de" ? ["de"] : ["en"]
        PluginParameter { name: "osm.useragent"; value: "dolphin-photo-peek/1.0 (+https://github.com/gehmacher-valentin/dolphin-photo-peek)" }
        PluginParameter { name: "osm.geocoding.host"; value: "https://nominatim.openstreetmap.org" }
    }

    // Ortsname („Bratislava, Slowakei“)
    GeocodeModel {
        id: geo
        plugin: osm
        autoUpdate: false
        onStatusChanged: {
            if (status === GeocodeModel.Error) console.log("Geocoding-Fehler:", errorString)
            if (status === GeocodeModel.Ready && count > 0) {
                var a = get(0).address
                var teile = []
                var ort = a.city || a.district || a.county
                if (a.street) teile.push(a.street)
                if (ort) teile.push(ort)
                if (a.country) teile.push(a.country)
                wurzel.ortsname = teile.length ? teile.join(", ") : a.text
            }
        }
    }
    Component.onCompleted: ortSuchen()
    onPunktChanged: ortSuchen()
    function ortSuchen() {
        ortsname = ""
        karte.center = punkt
        karte.zoomLevel = 14
        if (punkt.isValid) { geo.query = punkt; geo.update() }
    }

    // ── Karte (abgerundet) ──────────────────────────────────────────────────
    Item {
        id: kartenFlaeche
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Map {
            id: karte
            anchors.fill: parent
            plugin: vektor
            center: wurzel.punkt
            zoomLevel: 14
            minimumZoomLevel: 2
            maximumZoomLevel: 19
            copyrightsVisible: false
            color: "#1b1b1b"

            // Ziehen + Mausrad
            DragHandler {
                id: ziehen
                target: null
                onTranslationChanged: (delta) => karte.pan(-delta.x, -delta.y)
            }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                rotationScale: 1 / 120
                property: "zoomLevel"
            }
            PinchHandler {
                target: null
                onScaleChanged: (delta) => karte.zoomLevel += Math.log2(delta)
            }

            MapQuickItem {   // Markierung: schlichter roter Punkt mit weißem Rand
                coordinate: wurzel.punkt
                anchorPoint.x: punktMarke.width / 2
                anchorPoint.y: punktMarke.height / 2
                sourceItem: Rectangle {
                    id: punktMarke
                    width: 14; height: 14; radius: 7
                    color: "#ff2b20"
                    border.color: "white"; border.width: 2
                }
            }
        }
    }
    Rectangle { id: maske; anchors.fill: parent; radius: 12; visible: false; layer.enabled: true }
    MultiEffect {
        anchors.fill: parent
        source: kartenFlaeche
        maskEnabled: true
        maskSource: maske
    }
    Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.color: "#2f2f2f" }

    // ── Bedienelemente ──────────────────────────────────────────────────────
    component KartenKnopf: AbstractButton {
        id: kk
        property string symbol
        width: 30; height: 30
        hoverEnabled: true
        background: Rectangle {
            radius: 8
            color: kk.down ? "#e6303030" : kk.hovered ? "#e6383838" : "#d9202020"
            border.color: "#40ffffff"
        }
        contentItem: Kirigami.Icon { source: kk.symbol; isMask: true; color: "#ededed"; width: 16; height: 16 }
    }
    Column {
        anchors { right: parent.right; top: parent.top; margins: 10 }
        spacing: 6
        KartenKnopf { symbol: "zoom-in"; onClicked: karte.zoomLevel = Math.min(karte.maximumZoomLevel, karte.zoomLevel + 1) }
        KartenKnopf { symbol: "zoom-out"; onClicked: karte.zoomLevel = Math.max(karte.minimumZoomLevel, karte.zoomLevel - 1) }
        KartenKnopf {
            symbol: "mark-location"
            onClicked: { karte.center = wurzel.punkt; karte.zoomLevel = 14 }
            ToolTip.visible: hovered; ToolTip.text: wurzel.zurueckText; ToolTip.delay: 500
        }
    }
    Text {   // Pflicht-Namensnennung
        anchors { right: parent.right; bottom: parent.bottom; margins: 6 }
        text: "© OpenFreeMap · © OpenMapTiles · © OpenStreetMap"
        color: "#99ffffff"
        font.pixelSize: 9
        style: Text.Outline; styleColor: "#80000000"
    }
}
