"""Offline test. Never contacts the desktop."""
from shortcuts import actions, apply, bindings, primary, secondary, read


class FakeBus:
    def __init__(self):
        self.rows = [[k] for k in primary] + [[0xc000054], [0x9000033], []]
        self.conflict = False

    def shortcut(self, action):
        return self.rows[actions.index(action)]

    def getGlobalShortcutsByKey(self, key):
        if self.conflict and key == secondary[0]:
            return [("other", "", "external")]
        return [(a[1], "", a[0]) for a in actions if key in self.shortcut(a)]

    def setForeignShortcut(self, action, keys):
        self.rows[actions.index(action)] = []
        assert all(not self.getGlobalShortcutsByKey(k) for k in keys)
        self.rows[actions.index(action)] = list(keys)


bus = FakeBus()
original = read(bus)
target = bindings(original)
assert target[:3] == [[k] for k in secondary]
assert target[3:] == [[0xc000054, primary[0]], [0x9000033, primary[1]], [primary[2]]]
apply(bus, target)
apply(bus, target)
apply(bus, original)
assert read(bus) == original
bus.conflict = True
try:
    apply(bus, target)
except RuntimeError as error:
    assert "conflict" in str(error)
else:
    raise AssertionError("Expected a conflict")
assert read(bus) == original
print("Install, repeat, restore and conflict checks passed")
