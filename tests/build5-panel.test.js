// Run with node; mocks the documented Plasma scripting API, not a live shell.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "../files/system/usr/share/kinoite/defaults/panel.js"), "utf8");
const recorded = {};
function widget(type) {
    return {
        writeConfig(key, value) {
            recorded[type + "/" + this.currentConfigGroup.join("/") + "/" + key] = JSON.parse(JSON.stringify(value));
        }
    };
}
const types = ["org.kde.plasma.icontasks", "org.kde.plasma.kickoff", "org.kde.plasma.digitalclock"];
const widgets = Object.fromEntries(types.map(type => [type, widget(type)]));
const panel = { widgets: type => widgets[type] ? [widgets[type]] : [] };
const unrelated = { location: "top", widgets: () => [] };
vm.runInNewContext(source, { panels: () => [panel, unrelated] });
assert.equal(panel.location, "bottom");
assert.equal(panel.height, 46);
assert.equal(panel.floating, true);
assert.equal(unrelated.location, "top");
assert.deepEqual(recorded["org.kde.plasma.icontasks/General/launchers"], [
    "preferred://filemanager",
    "applications:com.brave.Browser.desktop",
    "applications:steam.desktop",
    "applications:com.discordapp.Discord.desktop",
    "applications:org.mozilla.firefox.desktop"
]);
assert.equal(recorded["org.kde.plasma.kickoff/General/icon"], "start-here");
assert.deepEqual(recorded["org.kde.plasma.kickoff/General/systemFavorites"], ["suspend", "hibernate", "reboot", "shutdown"]);
assert.equal(recorded["org.kde.plasma.digitalclock/Appearance/fontWeight"], 400);
assert.equal(recorded["org.kde.plasma.digitalclock/Appearance/use24hFormat"], 2);
vm.runInNewContext(source, { panels: () => [] });
console.log("Build 5 panel API mock passed");
