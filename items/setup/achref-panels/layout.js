(() => {
    const panelProperties = ["location", "lengthMode", "minimumLength", "maximumLength", "height", "floating"];
    const nativeWidgets = [
        "org.kde.plasma.kickoff", "org.kde.plasma.pager", "org.kde.plasma.icontasks",
        "org.kde.plasma.marginsseparator", "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock"
    ];

    function snapshot(panel) {
        const settings = {};
        for (const key of panelProperties) {
            settings[key] = panel[key];
        }
        return settings;
    }

    function revert(panel, settings) {
        for (const key of panelProperties) {
            if (panel[key] !== settings[key]) {
                panel[key] = settings[key];
            }
        }
    }

    function apply() {
        const targets = new Map();
        for (const output of request.outputs) {
            const screen = screenForConnector(output.connector);
            if (screen >= 0 && !targets.has(screen)) {
                targets.set(screen, output);
            }
        }
        if (targets.size === 0) {
            throw new Error("Plasma could not match the selected display. Open Display Configuration and try again.");
        }

        const existing = panels();
        const checkpoints = [];
        for (const [screen, style] of targets) {
            const taskPanels = existing.filter(panel => !panel.locked && panel.screen === screen
                && panel.widgets().some(widget => ["org.kde.plasma.icontasks", "org.kde.plasma.taskmanager"].includes(widget.type)));
            const panel = style.edge === "top"
                ? taskPanels.find(item => item.location === "bottom") || taskPanels.find(item => item.location === "top")
                : taskPanels.find(item => item.location === style.edge) || taskPanels[0];
            if (style.edge === "top") {
                if (!panel) throw new Error("No unlocked horizontal task panel on " + style.connector);
                if (existing.some(item => item !== panel && item.screen === screen && item.location === "top"))
                    throw new Error("Another panel already occupies the top of " + style.connector);
            }
            if (!panel && existing.some(item => item.screen === screen && item.locked)) {
                throw new Error("A panel on " + style.connector + " is locked.");
            }
            const next = {location: style.edge, lengthMode: "fill", height: style.height, floating: style.floating};
            if (panel && Object.keys(next).every(key => panel[key] === next[key])) {
                continue;
            }
            checkpoints.push({screen, panel, next, created: false, id: panel ? panel.id : null, previous: panel ? snapshot(panel) : null});
        }

        const started = [];
        try {
            for (const checkpoint of checkpoints) {
                started.push(checkpoint);
                if (!checkpoint.panel) {
                    checkpoint.panel = new Panel("org.kde.panel");
                    checkpoint.created = true;
                    checkpoint.id = checkpoint.panel.id;
                    checkpoint.panel.screen = checkpoint.screen;
                    for (const widget of nativeWidgets) {
                        if (!checkpoint.panel.addWidget(widget)) {
                            throw new Error("Plasma could not add " + widget);
                        }
                    }
                }
                Object.assign(checkpoint.panel, checkpoint.next);
                checkpoint.widgets = Array.from(checkpoint.panel.widgetIds);
            }
        } catch (error) {
            for (const checkpoint of started.reverse()) {
                if (checkpoint.created) {
                    checkpoint.panel.remove();
                } else if (checkpoint.panel) {
                    revert(checkpoint.panel, checkpoint.previous);
                }
            }
            throw error;
        }

        return checkpoints.map(({id, created, previous, next, widgets}) => ({id, created, previous, next, widgets}));
    }

    function restore() {
        const changes = [];
        for (const checkpoint of request.changes.slice().reverse()) {
            const panel = panelById(checkpoint.id);
            if (!panel) {
                continue;
            }
            if (panel.locked) {
                throw new Error("Unlock panel " + checkpoint.id + " before restoring it.");
            }
            if (Object.keys(checkpoint.next).some(key => panel[key] !== checkpoint.next[key])) {
                throw new Error("Panel " + checkpoint.id + " was edited after this preset. Restore skipped to preserve those changes.");
            }
            if (checkpoint.created && JSON.stringify(Array.from(panel.widgetIds)) !== JSON.stringify(checkpoint.widgets)) {
                throw new Error("Panel " + checkpoint.id + " has a different widget list. Restore skipped to preserve those widgets.");
            }
            changes.push({panel, checkpoint});
        }
        for (const {panel, checkpoint} of changes) {
            if (checkpoint.created) {
                panel.remove();
            } else {
                revert(panel, checkpoint.previous);
            }
        }
        return changes.length;
    }

    print(JSON.stringify(request.operation === "apply" ? apply() : restore()));
})();
