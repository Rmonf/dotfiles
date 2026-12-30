import QtQuick

// Turns wheel events into whole steps: 1 per mouse notch (120 units), accumulated for touchpads.
// Sideways scrolling and changes of direction never count as a step.
QtObject {
    property real _rest: 0

    // Positive = up / away from the user
    function steps(event: var): int {
        const dy = event.angleDelta.y;
        if (dy === 0) return 0;
        if (_rest * dy < 0) _rest = 0;
        _rest += dy;
        const n = Math.trunc(_rest / 120);
        _rest -= n * 120;
        return n;
    }
}
