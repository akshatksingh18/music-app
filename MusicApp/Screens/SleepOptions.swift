import MusicCore
import SwiftUI

struct SleepOptions: View {
    @Environment(MusicService.self) private var music

    var body: some View {
        Section("Pause music after") {
            ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                Button("\(minutes) minutes") { music.setSleepTimer(.at(Date().addingTimeInterval(Double(minutes) * 60))) }
            }
            Button("End of this song") { music.setSleepTimer(.songs(1)) }
            ForEach([3, 5], id: \.self) { count in
                Button("After \(count) songs") { music.setSleepTimer(.songs(count)) }
            }
            // A list YouTube Music keeps adding to has no end.
            if music.upNext.isPhoneList, music.upNext.tail == nil {
                Button("End of \(music.upNext.contextName ?? "this list")") { music.setSleepTimer(.endOfList) }
            }
            // A running timer can be stretched without starting over.
            switch music.sleepTimer {
            case .at(let date):
                Button("Add 10 minutes", systemImage: "plus") { music.setSleepTimer(.at(max(date, Date()).addingTimeInterval(600))) }
            case .songs:
                Button("One more song", systemImage: "plus") { music.setSleepTimer(.songs((music.sleepSongsLeft ?? 1) + 1)) }
            case .endOfList, nil:
                EmptyView()
            }
            if music.sleepTimer != nil {
                Button("Turn off", role: .destructive) { music.setSleepTimer(nil) }
            }
        }
    }
}
