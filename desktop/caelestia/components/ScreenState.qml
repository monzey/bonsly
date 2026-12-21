import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property bool openvide
    property bool dashboard
    property bool utilities
    property bool sidebar

    // The launcher can also create a named workspace in two steps.
    property string workspaceStep: ""
    property string workspaceName: ""

    onLauncherChanged: {
        if (!launcher) {
            workspaceName = "";
            workspaceStep = "";
        }
    }

    // Dashboard state
    property int dashboardTab
    property date dashboardDate: new Date()

    // Openvide state
    property string openvideMode: "new"
    property string openvideTarget: ""
}
