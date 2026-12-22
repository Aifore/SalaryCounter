import CoreGraphics
import Foundation

var failures = 0

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        failures += 1
        fputs("FAIL \(message)\n", stderr)
    }
}

func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0001 }

func gregorian(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

let shanghai = gregorian("Asia/Shanghai")

func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0,
        in calendar: Calendar = shanghai) -> Date {
    calendar.date(from: DateComponents(
        year: year, month: month, day: day, hour: hour, minute: minute, second: second
    ))!
}

// 月薪 21750、21.75 天：日薪 1000。9 点到 18 点扣一小时午休：每小时 125。
var settings = SalarySettings()
settings.monthlySalary = 21_750

func snap(_ date: Date, _ custom: SalarySettings? = nil, in calendar: Calendar = shanghai) -> SalarySnapshot {
    SalaryCalculator(settings: custom ?? settings, calendar: calendar).snapshot(at: date)
}

// 2026-12-22 是周二
check(near(snap(at(2026, 12, 22, 10)).hourly, 125), "hourly rate leaves out lunch")
check(snap(at(2026, 12, 22, 8, 59, 59)).status == .beforeWork, "before work")
check(snap(at(2026, 12, 22, 8, 59, 59)).todayEarned == 0, "nothing earned before work")
check(snap(at(2026, 12, 22, 8)).hint == "距上班 01:00:00", "countdown to work")
check(snap(at(2026, 12, 22, 9)).status == .working, "work starts at nine")
check(near(snap(at(2026, 12, 22, 11)).todayEarned, 250), "two morning hours")
check(snap(at(2026, 12, 22, 12, 30)).status == .lunch, "lunch")
check(near(snap(at(2026, 12, 22, 12, 30)).todayEarned, 375), "lunch does not pay")
check(near(snap(at(2026, 12, 22, 13)).todayEarned, 375), "back from lunch")
check(near(snap(at(2026, 12, 22, 15)).todayEarned, 625), "afternoon after lunch")
check(near(snap(at(2026, 12, 22, 18)).todayEarned, 1000), "a full day at closing time")
check(snap(at(2026, 12, 22, 18)).status == .offWork, "off work at six")
check(near(snap(at(2026, 12, 22, 23, 59, 59)).todayEarned, 1000), "the day's pay stays put")
check(snap(at(2026, 12, 26, 15)).status == .restDay, "Saturday is a rest day")
check(snap(at(2026, 12, 26, 15)).todayEarned == 0, "rest days do not pay")

var noLunch = settings
noLunch.lunchEnabled = false
check(near(snap(at(2026, 12, 22, 18), noLunch).todayEarned, 1000), "a full day without lunch pays the same")
check(snap(at(2026, 12, 22, 12, 30), noLunch).status == .working, "no lunch break")

// 本月累计：和逐天查日历的结果对照，覆盖不同的月初星期、闰年和自定义工作日
check(near(snap(at(2026, 12, 1, 8)).monthEarned, 0), "the month starts at zero")
check(near(snap(at(2026, 12, 22, 8)).monthEarned, 15_000), "15 workdays before 22 December")
check(near(snap(at(2026, 12, 31, 20)).monthEarned, 23_000), "23 workdays in December 2026")
let weekdaySets: [Set<Int>] = [[2, 3, 4, 5, 6], [1, 7], [1, 2, 3, 4, 5, 6, 7], []]
for weekdays in weekdaySets {
    var custom = settings
    custom.workWeekdays = weekdays
    var day = at(2027, 12, 1)
    var expected = 0.0
    while day < at(2028, 4, 1) {
        if shanghai.component(.day, from: day) == 1 { expected = 0 }
        check(near(snap(day, custom).monthEarned, expected), "month total on \(day) for \(weekdays.sorted())")
        if weekdays.contains(shanghai.component(.weekday, from: day)) { expected += 1000 }
        day = shanghai.date(byAdding: .day, value: 1, to: day)!
    }
}

// 夏令时切换当天（纽约 2026-03-08，周日）按钟面时间算
let newYork = gregorian("America/New_York")
var sunday = settings
sunday.workWeekdays = [1]
let dstDay = snap(at(2026, 3, 8, 11, in: newYork), sunday, in: newYork)
check(near(dstDay.todayEarned, 250), "DST day uses wall-clock time")

// 错误提示要指向真正的问题
let noon = at(2026, 12, 22, 12)
var reversed = settings
reversed.endMinutes = reversed.startMinutes
check(snap(noon, reversed).status == .invalid, "reversed hours are invalid")
check(snap(noon, reversed).hint == "下班时间需晚于上班时间", "reversed hours message")
var allLunch = settings
allLunch.lunchStartMinutes = 9 * 60
allLunch.lunchEndMinutes = 18 * 60
check(snap(noon, allLunch).hint == "午休不能占满上班时间", "lunch covering the day message")
let badDays: [Double] = [0, -1, .nan]
for days in badDays {
    var bad = settings
    bad.workDaysPerMonth = days
    check(snap(noon, bad).status == .invalid, "\(days) paid days is invalid")
    check(snap(noon, bad).hint == "每月计薪天数需大于 0", "\(days) paid days message")
    check(snap(noon, bad).todayEarned == 0, "\(days) paid days earns nothing")
}
check(SalaryCalculator(settings: settings).scheduleProblem == nil, "default hours are fine")
check(SalaryCalculator(settings: settings).workDaysProblem == nil, "default paid days are fine")

// 只有看得出变化才刷新界面。每小时 125，一分钱约 0.29 秒。
func key(_ date: Date, _ decimals: Int = 2) -> DisplayKey {
    DisplayKey(snapshot: snap(date), at: date, decimals: decimals)
}
let work = at(2026, 12, 22, 10)
check(key(work.addingTimeInterval(0.05)) == key(work.addingTimeInterval(0.15)), "no visible change, no refresh")
check(key(work.addingTimeInterval(0.05)) != key(work.addingTimeInterval(0.45)), "a new cent refreshes")
check(key(work.addingTimeInterval(0.05), 4) != key(work.addingTimeInterval(0.15), 4), "more decimals refresh sooner")
let night = at(2026, 12, 22, 22)
check(key(night.addingTimeInterval(0.1)) == key(night.addingTimeInterval(0.9)), "at most once a second after work")
check(key(night) != key(night.addingTimeInterval(1)), "the clock still moves after work")
check(WorkStatus.working.refreshInterval < WorkStatus.offWork.refreshInterval, "slower after work")

// 小窗位置
let screen = CGRect(x: 0, y: 80, width: 1440, height: 795)
func reachable(_ x: CGFloat, _ y: CGFloat, _ screens: [CGRect] = [screen]) -> Bool {
    WindowPlacement.isReachable(CGRect(x: x, y: y, width: 108, height: 112), on: screens)
}
check(reachable(600, 300), "inside the screen")
check(reachable(600, 40), "overlapping the Dock")
check(reachable(1400, 300), "hanging over the edge")
check(!reachable(1430, 300), "only a sliver left")
check(!reachable(1440, 300), "just past the edge")
check(!reachable(2000, 300), "on a display that is gone")
check(!reachable(600, 300, []), "no displays")
let externalScreen = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
check(reachable(2000, 300, [screen, externalScreen]), "on the second display")

if failures == 0 {
    print("salary checks passed")
} else {
    fputs("\(failures) failed\n", stderr)
    exit(1)
}
