// Personal Kinoite: run only from Fedora's initial/default layout script.
// Reuse its panel and widgets, preserving upstream locale-specific input
// methods and initial desktop creation. Never load a machine's appletsrc.
(function () {
    const allPanels = panels();
    for (const panel of allPanels) {
        const tasks = panel.widgets("org.kde.plasma.icontasks");
        if (!tasks.length) continue;

        panel.location = "bottom";
        panel.height = 46;
        panel.floating = true;

        tasks[0].currentConfigGroup = ["General"];
        tasks[0].writeConfig("launchers", [
            "preferred://filemanager",
            "applications:com.brave.Browser.desktop",
            "applications:steam.desktop",
            "applications:com.discordapp.Discord.desktop",
            "applications:org.mozilla.firefox.desktop"
        ]);

        for (const launcher of panel.widgets("org.kde.plasma.kickoff")) {
            launcher.currentConfigGroup = ["General"];
            launcher.writeConfig("icon", "start-here");
            launcher.writeConfig("systemFavorites", ["suspend", "hibernate", "reboot", "shutdown"]);
        }
        for (const clock of panel.widgets("org.kde.plasma.digitalclock")) {
            clock.currentConfigGroup = ["Appearance"];
            clock.writeConfig("fontWeight", 400);
            clock.writeConfig("use24hFormat", 2);
        }
    }
})();
