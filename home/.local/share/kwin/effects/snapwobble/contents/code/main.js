"use strict";

// Smooth transition for windows snapped by the "Snap Layouts" KWin script.
// The script marks a window by setting its opacity to 0.991 for a moment;
// only geometry changes of marked windows are animated.
class SnapTransition {
    constructor() {
        effect.configChanged.connect(this.loadConfig.bind(this));
        effect.animationEnded.connect(this.onAnimationEnded.bind(this));
        effects.windowAdded.connect(this.manage.bind(this));
        for (const window of effects.stackingOrder) {
            this.manage(window);
        }
        this.loadConfig();
    }

    loadConfig() {
        this.duration = animationTime(280);
    }

    manage(window) {
        window.windowFrameGeometryChanged.connect(this.onGeometryChanged.bind(this));
    }

    isMarked(window) {
        return Math.abs(window.opacity - 0.991) < 0.003;
    }

    onAnimationEnded(window) {
        delete window.snapFrom;
        delete window.snapAnimation;
    }

    onGeometryChanged(window, oldGeometry) {
        if (!window.visible || !this.isMarked(window) || window.move || window.resize) {
            return;
        }
        const to = window.geometry;
        // Position and size can arrive as separate updates: always animate
        // from where the window was before the snap started.
        const from = window.snapFrom || Object.assign({}, oldGeometry);
        if (from.x === to.x && from.y === to.y && from.width === to.width && from.height === to.height) {
            return;
        }
        if (window.snapAnimation) {
            cancel(window.snapAnimation);
        }
        window.snapFrom = from;
        window.snapAnimation = animate({
            window: window,
            duration: this.duration,
            animations: [{
                type: Effect.Size,
                from: { value1: from.width, value2: from.height },
                to: { value1: to.width, value2: to.height },
                curve: QEasingCurve.OutCubic
            }, {
                type: Effect.Translation,
                from: {
                    value1: from.x - to.x - (to.width / 2 - from.width / 2),
                    value2: from.y - to.y - (to.height / 2 - from.height / 2)
                },
                to: { value1: 0, value2: 0 },
                curve: QEasingCurve.OutCubic
            }]
        });
    }
}

new SnapTransition();
