pragma Singleton
import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common

QtObject {
  id: root

  readonly property string wireplumberConfigDir:
    StandardPaths.writableLocation(StandardPaths.ConfigLocation)
      + "/wireplumber/wireplumber.conf.d"
  readonly property string wireplumberScriptDir:
    StandardPaths.writableLocation(StandardPaths.GenericDataLocation)
      + "/wireplumber/scripts"
  readonly property string ruleConfigPath:
    root.wireplumberConfigDir + "/60-headphone-volume-cap.conf"
  readonly property string ruleScriptPath:
    root.wireplumberScriptDir + "/headphone-volume-cap.lua"
  readonly property string policyPath:
    StandardPaths.writableLocation(StandardPaths.ConfigLocation)
      + "/myquickshell/headphone-volume-policy.conf"

  property bool checking: true
  property bool checkStarted: false
  property bool ruleInstalled: false
  property bool busy: false
  property string errorMessage: ""
  property bool applyPending: false
  readonly property bool setupPromptPending:
    !root.checking && !root.ruleInstalled && !SettingsData.headphoneVolumeRulePromptSeen
  readonly property bool enabled:
    root.ruleInstalled && SettingsData.headphoneVolumeRuleEnabled
  readonly property string statusMessage: {
    if (root.errorMessage)
      return root.errorMessage
    if (root.checking)
      return "Checking headphone volume rule…"
    if (root.busy)
      return "Applying headphone volume settings…"
    if (!root.ruleInstalled)
      return "Not installed"
    return root.enabled
      ? "Applied when wired or Bluetooth headphones connect"
      : "Installed, currently off"
  }

  function checkForRule() {
    if (root.checkStarted || !SettingsData._hasLoaded)
      return
    root.checkStarted = true
    root.checking = true
    configCheckProc.command = ["test", "-f", root.ruleConfigPath]
    configCheckProc.running = true
  }

  function finishCheck(configExists) {
    if (!configExists) {
      root.ruleInstalled = false
      root.checking = false
      return
    }
    scriptCheckProc.command = ["test", "-f", root.ruleScriptPath]
    scriptCheckProc.running = true
  }

  function finishScriptCheck(scriptExists) {
    root.ruleInstalled = scriptExists
    root.checking = false
    if (scriptExists && !SettingsData.headphoneVolumeRulePromptSeen)
      SettingsData.set("headphoneVolumeRulePromptSeen", true)
  }

  function acceptSetup() {
    SettingsData.setMany({
      headphoneVolumeRuleEnabled: true,
      headphoneVolumeRulePromptSeen: true
    })
    root.installRule()
  }

  function dismissSetup() {
    SettingsData.setMany({
      headphoneVolumeRuleEnabled: false,
      headphoneVolumeRulePromptSeen: true
    })
  }

  function setEnabled(value) {
    SettingsData.set("headphoneVolumeRuleEnabled", value)
    SettingsData.set("headphoneVolumeRulePromptSeen", true)
    if (value && !root.ruleInstalled) {
      root.installRule()
    } else if (root.ruleInstalled) {
      root.schedulePolicyUpdate()
    }
  }

  function setLimit(value) {
    const limit = Math.max(0.1, Math.min(1, Number(value)))
    SettingsData.set("headphoneVolumeRuleLimit", limit)
    if (root.ruleInstalled)
      root.schedulePolicyUpdate()
  }

  function installRule() {
    if (root.busy)
      return
    if (root.ruleInstalled) {
      root.schedulePolicyUpdate()
      return
    }
    root.errorMessage = ""
    root.busy = true
    preflightConfigProc.command = ["test", "!", "-e", root.ruleConfigPath]
    preflightConfigProc.running = true
  }

  function schedulePolicyUpdate() {
    if (!root.ruleInstalled)
      return
    if (root.busy) {
      root.applyPending = true
      return
    }
    root.errorMessage = ""
    root.busy = true
    policyFile.setText(
      "enabled=" + (SettingsData.headphoneVolumeRuleEnabled ? "true" : "false") + "\n"
      + "max_volume=" + Number(SettingsData.headphoneVolumeRuleLimit).toFixed(3) + "\n"
    )
  }

  function fail(message) {
    root.busy = false
    root.errorMessage = message
  }

  function restartWirePlumber() {
    restartProc.running = true
  }

  Component.onCompleted: Qt.callLater(root.checkForRule)

  property Connections settingsConnections: Connections {
    target: SettingsData
    function onSettingsApplied() {
      root.checkForRule()
    }
  }

  property FileView policyFile: FileView {
    path: root.policyPath
    atomicWrites: true
    onSaved: root.restartWirePlumber()
    onSaveFailed: function(message) {
      root.fail("Could not save headphone volume settings: " + message)
    }
  }

  property Process configCheckProc: Process {
    id: configCheckProc
    onExited: function(exitCode) {
      root.finishCheck(exitCode === 0)
    }
  }

  property Process scriptCheckProc: Process {
    id: scriptCheckProc
    onExited: function(exitCode) {
      root.finishScriptCheck(exitCode === 0)
    }
  }

  property Process preflightConfigProc: Process {
    id: preflightConfigProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.fail("A WirePlumber config already exists at the install path; it was left unchanged.")
        return
      }
      preflightScriptProc.command = ["test", "!", "-e", root.ruleScriptPath]
      preflightScriptProc.running = true
    }
  }

  property Process preflightScriptProc: Process {
    id: preflightScriptProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.fail("A WirePlumber script already exists at the install path; it was left unchanged.")
        return
      }
      createDirsProc.running = true
    }
  }

  property Process createDirsProc: Process {
    id: createDirsProc
    command: [
      "mkdir", "-p",
      root.wireplumberConfigDir,
      root.wireplumberScriptDir,
      StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/myquickshell"
    ]
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.fail("Could not create the per-user WirePlumber directories.")
        return
      }
      installScriptProc.command = [
        "cp", "-n",
        Quickshell.shellDir + "/Services/HeadphoneVolume/headphone-volume-cap.lua",
        root.ruleScriptPath
      ]
      installScriptProc.running = true
    }
  }

  property Process installScriptProc: Process {
    id: installScriptProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.fail("Could not install the headphone volume rule script.")
        return
      }
      installConfigProc.command = [
        "cp", "-n",
        Quickshell.shellDir + "/Services/HeadphoneVolume/60-headphone-volume-cap.conf",
        root.ruleConfigPath
      ]
      installConfigProc.running = true
    }
  }

  property Process installConfigProc: Process {
    id: installConfigProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.fail("Could not install the WirePlumber rule configuration.")
        return
      }
      verifyConfigProc.command = ["test", "-f", root.ruleConfigPath]
      verifyConfigProc.running = true
    }
  }

  property Process verifyConfigProc: Process {
    id: verifyConfigProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.fail("A WirePlumber config file already exists at the install path.")
        return
      }
      verifyScriptProc.command = ["test", "-f", root.ruleScriptPath]
      verifyScriptProc.running = true
    }
  }

  property Process verifyScriptProc: Process {
    id: verifyScriptProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.fail("A WirePlumber script already exists at the install path.")
        return
      }
      root.ruleInstalled = true
      root.busy = false
      root.schedulePolicyUpdate()
    }
  }

  property Process restartProc: Process {
    id: restartProc
    command: ["systemctl", "--user", "restart", "wireplumber.service"]
    onExited: function(exitCode) {
      root.busy = false
      if (exitCode !== 0)
        root.errorMessage = "Rule saved, but WirePlumber could not be restarted."
      if (root.applyPending) {
        root.applyPending = false
        root.schedulePolicyUpdate()
      }
    }
  }
}
