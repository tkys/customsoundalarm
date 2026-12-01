import WidgetKit
import SwiftUI

@main
struct CustomSoundAlarmWidgetBundle: WidgetBundle {
    var body: some Widget {
        AlarmLiveActivity()
        RemainingAlarmsLiveActivity()
        OpenAlarmListControl()
        AddAlarmControl()
    }
}
