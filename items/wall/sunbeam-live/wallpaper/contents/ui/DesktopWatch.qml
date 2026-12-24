// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: techonerd
// DesktopWatch.qml: is any window open on this screen, on the desktop and activity in use?
// Loaded on its own, so the wallpaper still works where there is no task list (the lock screen).

import QtQuick
import org.kde.kwindowsystem
import org.kde.taskmanager as TaskManager

Item {
    id: watch

    required property rect screenGeometry
    readonly property bool covered: tasks.count > 0 && !KWindowSystem.showingDesktop

    TaskManager.VirtualDesktopInfo { id: desktops }
    TaskManager.ActivityInfo { id: activities }

    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        sortMode: TaskManager.TasksModel.SortDisabled
        filterByScreen: true
        screenGeometry: watch.screenGeometry
        filterByVirtualDesktop: true
        virtualDesktop: desktops.currentDesktop
        filterByActivity: true
        activity: activities.currentActivity
        filterMinimized: true
    }
}
