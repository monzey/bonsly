pragma Singleton

import Quickshell
import Caelestia
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

Searcher {
    id: root

    function launch(entry: DesktopEntry): void {
        appDb.incrementFrequency(entry.id);

        if (entry.runInTerminal)
            Quickshell.execDetached({
                command: [...GlobalConfig.general.apps.terminal, `${Quickshell.shellDir}/assets/wrap_term_launch.sh`, ...entry.command],
                workingDirectory: entry.workingDirectory
            });
        else
            entry.execute();
    }

    function launchInWorkspace(entry: DesktopEntry, screenState: ScreenState): void {
        const command = entry.runInTerminal ? [...GlobalConfig.general.apps.terminal, `${Quickshell.shellDir}/assets/wrap_term_launch.sh`, ...entry.command] : [...entry.command];
        const cwd = entry.workingDirectory;
        appDb.incrementFrequency(entry.id);
        const workspace = focusWorkspace(screenState);
        if (command.length === 0) {
            entry.execute();
            return;
        }
        launchOnWorkspace(command, cwd, workspace);
    }

    function launchCommand(command: string, screenState: ScreenState): void {
        if (!command.trim())
            return;
        const terminal = [...GlobalConfig.general.apps.terminal, `${Quickshell.shellDir}/assets/wrap_term_launch.sh`, Quickshell.env("SHELL") || "sh", "-c", command];
        if (screenState.workspaceStep === "app") {
            launchOnWorkspace(terminal, "", focusWorkspace(screenState));
        } else {
            screenState.launcher = false;
            Quickshell.execDetached(terminal);
        }
    }

    function focusWorkspace(screenState: ScreenState): string {
        const workspace = `name:dynamic-${screenState.workspaceName}-workspace`;
        screenState.launcher = false;
        Hypr.dispatch(Hypr.usingLua ? `hl.dsp.focus({ workspace = ${JSON.stringify(workspace)} })` : `workspace ${workspace}`);
        return workspace;
    }

    function launchOnWorkspace(command: list<string>, cwd: string, workspace: string): void {
        const quote = value => "'" + value.replace(/'/g, "'\\''") + "'";
        const shellCommand = (cwd ? `cd -- ${quote(cwd)} && ` : "") + "exec " + command.map(quote).join(" ");
        // Scope the new process to its workspace even if the user switches away
        // before its window maps.
        Hypr.dispatch(Hypr.usingLua ? `hl.dsp.exec_cmd(${JSON.stringify(shellCommand)}, { workspace = ${JSON.stringify(workspace)} })` : `exec [workspace ${workspace}] ${shellCommand}`);
    }

    function search(search: string): list<var> {
        const prefix = GlobalConfig.launcher.specialPrefix;

        if (search.startsWith(`${prefix}i `)) {
            keys = ["id", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}c `)) {
            keys = ["categories", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}d `)) {
            keys = ["comment", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}e `)) {
            keys = ["execString", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}w `)) {
            keys = ["startupClass", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}g `)) {
            keys = ["genericName", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}k `)) {
            keys = ["keywords", "name"];
            weights = [0.9, 0.1];
        } else {
            keys = ["name"];
            weights = [1];

            if (!search.startsWith(`${prefix}t `))
                return query(search).map(e => e.entry);
        }

        const results = query(search.slice(prefix.length + 2)).map(e => e.entry);
        if (search.startsWith(`${prefix}t `))
            return results.filter(a => a.runInTerminal);
        return results;
    }

    function selector(item: var): string {
        return keys.map(k => item[k]).join(" ");
    }

    list: appDb.apps
    useFuzzy: GlobalConfig.launcher.useFuzzy.apps

    AppDb {
        id: appDb

        path: `${Paths.state}/apps.sqlite`
        favouriteApps: GlobalConfig.launcher.favouriteApps
        entries: DesktopEntries.applications.values.filter(a => !Strings.testRegexList(GlobalConfig.launcher.hiddenApps, a.id))
    }
}
