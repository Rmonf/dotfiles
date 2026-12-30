import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"
import "../../services"

ColumnLayout {
    id: root

    spacing: Constants.spaceMd

    readonly property var detailMetrics: [
        { icon: "device_thermostat", label: "Feels Like", value: Math.round(WeatherService.feelsLikeC) + "°C" },
        { icon: "water_drop",        label: "Humidity",   value: WeatherService.humidity + "%" },
        { icon: "air",               label: "Wind",       value: WeatherService.windKmh + " km/h" }
    ]

    // Hero Current Weather Card
    GlassCard {
        variant: "well"
        Layout.fillWidth: true
        padding: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceMd

            Rectangle {
                implicitWidth: 62
                implicitHeight: 62
                radius: Constants.radiusLg
                color: Theme.glassControlFill

                Icon {
                    anchors.centerIn: parent
                    icon: WeatherService.ready ? WeatherService.conditionIcon : "cloud_sync"
                    size: 36
                    filled: true
                    color: Theme.primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Constants.spaceMd

                    Text {
                        text: WeatherService.ready
                            ? (Math.round(WeatherService.tempC) + "°C")
                            : (WeatherService.loading ? "…" : "--°")
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: 32
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1

                        Text {
                            text: WeatherService.fullLocation
                            color: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeMd
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: WeatherService.ready
                                ? (WeatherService.conditionLabel + "  ·  H:" + Math.round(WeatherService.highC) + "°  L:" + Math.round(WeatherService.lowC) + "°")
                                : (WeatherService.errorText.length > 0 ? WeatherService.errorText : "Fetching forecast…")
                            color: Theme.textOnSurfaceVariant
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeSm
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                Text {
                    visible: WeatherService.ready && WeatherService.lastUpdatedText.length > 0
                    text: "Updated at " + WeatherService.lastUpdatedText + " · Open-Meteo"
                    color: Theme.alpha(Theme.textOnSurfaceVariant, 0.72)
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs - 1
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            GlassButton {
                icon: "refresh"
                iconOnly: true
                iconSize: 18
                implicitWidth: 36
                implicitHeight: 36
                Layout.alignment: Qt.AlignTop
                opacity: WeatherService.loading ? 0.5 : 1.0
                onClicked: WeatherService.refresh()
            }
        }
    }

    // 3 Metric Wells
    RowLayout {
        visible: WeatherService.ready
        Layout.fillWidth: true
        spacing: Constants.spaceMd

        Repeater {
            model: root.detailMetrics

            delegate: GlassCard {
                required property var modelData
                variant: "well"
                Layout.fillWidth: true
                padding: Constants.spaceMd

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Icon {
                        icon: modelData.icon
                        size: 16
                        filled: true
                        color: Theme.secondary
                    }

                    Text {
                        text: modelData.label
                        color: Theme.textOnSurfaceVariant
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                }

                Text {
                    text: modelData.value
                    color: Theme.textOnSurface
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeLg
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }

    // Next 6 Hours Forecast Strip
    GlassCard {
        visible: WeatherService.ready && WeatherService.hourly.length > 0
        variant: "well"
        title: "Next Hours"
        titleIcon: "schedule"
        Layout.fillWidth: true
        padding: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Repeater {
                model: WeatherService.hourly

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 82
                    radius: Constants.radiusSm
                    color: Theme.glassControlFill

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 3

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: modelData.hour
                            textFormat: Text.PlainText
                            color: Theme.textOnSurfaceVariant
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeXs - 1
                            font.features: ({ "tnum": 1 })
                        }

                        Icon {
                            Layout.alignment: Qt.AlignHCenter
                            icon: modelData.icon
                            size: 20
                            filled: true
                            color: Theme.primary
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: modelData.tempC + "°"
                            color: Theme.textOnSurface
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeSm
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            visible: modelData.precip > 0
                            text: modelData.precip + "%"
                            color: Theme.secondary
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeXs - 2
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }
        }
    }

    // 3-Day Forecast Card
    GlassCard {
        visible: WeatherService.ready && WeatherService.forecast.length > 0
        variant: "well"
        title: "Upcoming Days"
        titleIcon: "calendar_month"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Constants.spaceMd

            Repeater {
                model: WeatherService.forecast

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 82
                    radius: Constants.radiusMd
                    color: Theme.glassControlFill

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: modelData.day
                            color: Theme.textOnSurfaceVariant
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeXs
                            font.weight: Font.DemiBold
                        }

                        Icon {
                            Layout.alignment: Qt.AlignHCenter
                            icon: modelData.icon
                            size: 24
                            filled: true
                            color: Theme.primary
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: modelData.lowC + "° / " + modelData.highC + "°"
                            color: Theme.textOnSurface
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeSm
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }
        }
    }
}
