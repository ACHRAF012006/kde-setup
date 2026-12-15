(() => {
    const panelProperties = ["location", "lengthMode", "minimumLength", "maximumLength", "height", "floating"];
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
            const panel = taskPanels.find(item => item.location === "bottom")
                || taskPanels.find(item => item.location === "top");
            if (!panel) throw new Error("No unlocked horizontal task panel on " + style.connector);
            if (existing.some(item => item !== panel && item.screen === screen && item.location === "top"))
                throw new Error("Another panel already occupies the top of " + style.connector);
            const next = {location: style.edge, lengthMode: "fill", height: style.height, floating: style.floating};
            if (panel && Object.keys(next).every(key => panel[key] === next[key])) {
                continue;
            }
            checkpoints.push({screen, panel, next, id: panel.id, previous: snapshot(panel)});
        }

        const started = [];
        try {
            for (const checkpoint of checkpoints) {
                started.push(checkpoint);
                Object.assign(checkpoint.panel, checkpoint.next);
            }
        } catch (error) {
            for (const checkpoint of started.reverse()) {
                if (checkpoint.panel) {
                    revert(checkpoint.panel, checkpoint.previous);
                }
            }
            throw error;
        }

        return checkpoints.map(({id, previous, next}) => ({id, previous, next}));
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
            changes.push({panel, checkpoint});
        }
        for (const {panel, checkpoint} of changes) {
            revert(panel, checkpoint.previous);
        }
        return changes.length;
    }

    print(JSON.stringify(request.operation === "apply" ? apply() : restore()));
})();
