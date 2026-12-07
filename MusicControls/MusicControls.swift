import AppIntents
import SwiftUI
import WidgetKit

// Control Center and lock-screen controls for Music App. Each button runs one of the shared
// remote actions (Shared/RemoteIntents.swift), which iOS performs in the app's own process.

@main
struct MusicControlsBundle: WidgetBundle {
    var body: some Widget {
        PlayPauseControl()
        NextSongControl()
        PreviousSongControl()
        LikeSongControl()
    }
}

struct PlayPauseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.akshat.personal.musicapp.controls.playpause") {
            ControlWidgetButton(action: PlayPauseIntent()) {
                Label("Play or Pause", systemImage: "playpause.fill")
            }
        }
        .displayName("Play or Pause")
        .description("Pauses Music App, or carries on playing.")
    }
}

struct NextSongControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.akshat.personal.musicapp.controls.next") {
            ControlWidgetButton(action: NextSongIntent()) {
                Label("Next Song", systemImage: "forward.fill")
            }
        }
        .displayName("Next Song")
        .description("Skips to the next song in Music App.")
    }
}

struct PreviousSongControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.akshat.personal.musicapp.controls.previous") {
            ControlWidgetButton(action: PreviousSongIntent()) {
                Label("Previous Song", systemImage: "backward.fill")
            }
        }
        .displayName("Previous Song")
        .description("Goes back a song in Music App.")
    }
}

struct LikeSongControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.akshat.personal.musicapp.controls.like") {
            ControlWidgetButton(action: LikeSongIntent()) {
                Label("Like Song", systemImage: "heart.fill")
            }
        }
        .displayName("Like Song")
        .description("Adds the song playing in Music App to your liked songs.")
    }
}
