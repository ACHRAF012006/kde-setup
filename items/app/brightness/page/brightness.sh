#!/bin/sh
# Screens and night light, for the Brightness page.
#   brightness.sh                 -> lines: SCREEN name|label|brightness|max|internal  and  NIGHT key=value
#   brightness.sh set <name> <v>  -> set a screen's brightness (raw value), without Plasma's pop-up
#   brightness.sh night on|off | night temp <K> | night mode Automatic|Constant
q() { qdbus6 "$@" 2>/dev/null; }
sb=org.kde.ScreenBrightness
case "$1" in
set)
    q $sb /org/kde/ScreenBrightness/"$2" org.kde.ScreenBrightness.Display.SetBrightness "$3" 1 >/dev/null; exit ;;
night)
    case "$2" in
    on)   kwriteconfig6 --file kwinrc --group NightColor --key Active true ;;
    off)  kwriteconfig6 --file kwinrc --group NightColor --key Active false ;;
    temp) kwriteconfig6 --file kwinrc --group NightColor --key NightTemperature "$3" ;;
    mode) kwriteconfig6 --file kwinrc --group NightColor --key Mode "$3" ;;
    esac
    q org.kde.KWin /KWin reconfigure >/dev/null; exit ;;
esac
for n in $(q $sb /org/kde/ScreenBrightness $sb.DisplaysDBusNames); do
    p=/org/kde/ScreenBrightness/$n; d=$sb.Display
    echo "SCREEN $n|$(q $sb $p $d.Label)|$(q $sb $p $d.Brightness)|$(q $sb $p $d.MaxBrightness)|$(q $sb $p $d.IsInternal)"
done
nl=/org/kde/KWin/NightLight; ni=org.kde.KWin.NightLight
echo "NIGHT available=$(q org.kde.KWin $nl $ni.available)"
echo "NIGHT running=$(q org.kde.KWin $nl $ni.running)"
echo "NIGHT current=$(q org.kde.KWin $nl $ni.currentTemperature)"
echo "NIGHT target=$(q org.kde.KWin $nl $ni.targetTemperature)"
echo "NIGHT daylight=$(q org.kde.KWin $nl $ni.daylight)"
echo "NIGHT active=$(kreadconfig6 --file kwinrc --group NightColor --key Active --default false)"
echo "NIGHT temp=$(kreadconfig6 --file kwinrc --group NightColor --key NightTemperature --default 4500)"
echo "NIGHT mode=$(kreadconfig6 --file kwinrc --group NightColor --key Mode --default Automatic)"
