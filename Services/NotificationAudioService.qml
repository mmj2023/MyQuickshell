pragma Singleton
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Services.Notifications
import qs.Common

Singleton {
  id: root

  property var _soundSources: []
  property int _sourceIndex: -1
  property bool _tryNextOnError: false

  function playNotification(notification) {
    if (!SettingsData.notificationSoundsEnabled || !notification)
      return

    const hints = notification.hints || ({})
    if (Boolean(hints["suppress-sound"]))
      return

    const soundFile = String(hints["sound-file"] || "").trim()
    if (soundFile) {
      if (!soundFile.startsWith("/") && !soundFile.startsWith("file:")) {
        console.warn("NotificationAudioService: ignoring non-local sound-file hint")
        return
      }
      root.startPlayback([Qt.resolvedUrl(soundFile)], false)
      return
    }

    const explicitSoundName = String(hints["sound-name"] || "").trim()
    const category = String(hints.category || "").toLowerCase().split(".")[0]
    let defaultSoundName = "message-new-instant"
    if (category === "email")
      defaultSoundName = "message-new-email"
    else if (category === "call")
      defaultSoundName = "phone-incoming-call"
    else if (notification.urgency === NotificationUrgency.Critical)
      defaultSoundName = "dialog-error"
    const soundName = explicitSoundName || defaultSoundName
    if (!/^[A-Za-z0-9_.-]+$/.test(soundName)) {
      console.warn("NotificationAudioService: ignoring invalid sound-name hint")
      return
    }
    root.startPlayback(root.soundNameCandidates(soundName), true)
  }

  function soundNameCandidates(soundName) {
    const dataHome = Quickshell.env("XDG_DATA_HOME")
      || (Quickshell.env("HOME") + "/.local/share")
    const dataDirs = (Quickshell.env("XDG_DATA_DIRS") || "/usr/local/share:/usr/share")
      .split(":").filter(path => path.length > 0)
    const roots = [dataHome].concat(dataDirs)
    const themes = ["default", "freedesktop"]
    const extensions = ["oga", "ogg", "wav"]
    const candidates = []

    for (const rootPath of roots) {
      for (const theme of themes) {
        for (const extension of extensions) {
          candidates.push(Qt.resolvedUrl(rootPath + "/sounds/" + theme + "/stereo/"
            + soundName + "." + extension))
        }
      }
    }
    return candidates
  }

  function startPlayback(sources, tryNextOnError) {
    root._soundSources = sources
    root._sourceIndex = -1
    root._tryNextOnError = tryNextOnError
    player.stop()
    root.playNextSource()
  }

  function playNextSource() {
    root._sourceIndex++
    if (root._sourceIndex >= root._soundSources.length) {
      root._tryNextOnError = false
      if (root._soundSources.length > 0)
        console.warn("NotificationAudioService: no playable notification sound found")
      return
    }
    player.stop()
    player.source = root._soundSources[root._sourceIndex]
    player.play()
  }

  MediaPlayer {
    id: player
    autoPlay: false
    audioOutput: AudioOutput {
      volume: 0.65
    }

    onErrorOccurred: function(error, errorString) {
      if (root._tryNextOnError) {
        root.playNextSource()
      } else {
        console.warn("NotificationAudioService: sound playback failed:", errorString)
      }
    }
  }
}
