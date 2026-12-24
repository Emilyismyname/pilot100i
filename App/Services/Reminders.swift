import PerformanceCore
import UserNotifications

/// Messages the device shows by itself, also without a connection. The app cannot watch the weather while it is closed.
extension AppModel {
    func turnOnReminders() async {
        let isAllowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        state.wantsReminders = isAllowed
        if !isAllowed { problem = "Reminders are not allowed. You can change that in the device's Settings, under Notifications." }
        planReminders()
    }

    /// Replaces all planned messages, so none is left for a flight that moved.
    func planReminders() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for reminder in state.reminders(at: .now, zone: policy?.zone ?? .current, policy: policy) {
            let content = UNMutableNotificationContent()
            (content.title, content.body, content.sound) = (reminder.title, reminder.body, .default)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, reminder.date.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
        }
    }
}
