import SwiftUI
import StrandDesign
import StrandAnalytics
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Smart alarm (#207) — the iOS/macOS surface.
///
/// HONEST by design: a sideloaded, backgrounded app on iOS can't fire a dependable LOUD wake alarm
/// (that needs the critical-alert entitlement, which a non-App-Store build doesn't have), so this
/// platform deliberately does NOT offer a wake alarm. The dependable phone wake lives on Android,
/// which has the exact-alarm primitive. Here we offer the cross-platform WIND-DOWN nudge — a gentle
/// evening reminder — and we say plainly why there's no wake alarm, rather than promising one we
/// can't keep.
struct SmartAlarmView: View {
    // #766: this is now the ONE alarm surface. The strap's silent firmware wake-alarm used to live in a
    // separate card over in Automations, which let users conflate it with the wind-down reminder; it's
    // moved here so every wake/wind-down control sits together. Needs the model (to arm/disarm the strap
    // alarm over BLE) and the behavior store (the alarm's persisted on/time/weekdays).
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var behavior: BehaviorStore

    @State private var windDownOn = WindDownNudge.isEnabled
    /// Shown when the user flips the nudge on but notifications are denied at the OS level — the reminder
    /// can never fire, so we revert the switch and point them to Settings instead of failing silently.
    @State private var showNotifDeniedAlert = false
    // One wake schedule for the whole screen: the base time is `behavior.smartAlarmMinutes` (mirrored into
    // `WindDownNudge`), and these per-day overrides (PR#554) are read by both the strap alarm (#1864) and the
    // reminder. `perDayOn` reflects whether ANY override is set; `overrides` mirrors the store so the
    // pickers stay in sync.
    @State private var perDayOn = WindDownNudge.hasPerDayOverrides
    @State private var overrides: [Int: Int] = WindDownNudge.perDayWakeOverrides

    // #34: consecutive times the strap reported back a DIFFERENT alarm time than we sent (set in
    // FrameRouter). ≥2 = the strap is persistently refusing the alarm (a corrupted clock/alarm register),
    // which the strapRejectedCard surfaces with reset guidance. @AppStorage so it updates live.
    @AppStorage("alarm.rejectStreak") private var alarmRejectStreak = 0
    /// The fire skipped with "Skip next alarm" (`SmartAlarmSkip`), as epoch seconds; 0 when none.
    @AppStorage(SmartAlarmSkip.key) private var skippedFireEpoch: Double = 0
    /// Calendar weekday numbers laid out Monday-first (Mon…Sun → 2,3,4,5,6,7,1), matching AutomationsView.
    private nonisolated static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        // #766: retitled to "Alarms" because it now holds BOTH the strap's silent wake-alarm and the
        // evening wind-down reminder, so naming it "Wind-Down" undersold it. One surface, clearly labelled.
        ScreenScaffold(title: "Alarms",
                       subtitle: classicOnlySubtitle("Your strap wake-alarm and the evening wind-down reminder, in one place.")) {
            // The wake schedule comes first because both features below are read from it: the strap alarm
            // buzzes at it, the reminder is timed back from it. The honesty note closes the screen rather
            // than splitting the two features, and still sits below the alarm it describes.
            VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
                windowHero
                if Self.forge {
                    // New design: when it goes off first, then the alarm, the schedule and the evening.
                    strapRejectedCard
                    ForgeSectionHeading("Strap wake-alarm")
                    strapAlarmCard
                    if behavior.smartAlarmEnabled && strapAlarmWillArm {
                        ForgeSectionHeading("When the strap will not wake you")
                        strapAlarmLimitsCard
                    }
                    ForgeSectionHeading("Schedule")
                    wakeScheduleCard
                    ForgeSectionHeading("Evening")
                    windDownCard
                    DisclosureGroup {
                        honestyCard
                    } label: {
                        Text("The strap alarm is a silent buzz, not a sound")
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    .tint(StrandPalette.textSecondary)
                } else {
                    wakeScheduleCard
                    strapAlarmCard
                    strapRejectedCard   // #34: only shows when the strap keeps refusing the alarm
                    if behavior.smartAlarmEnabled && strapAlarmWillArm { strapAlarmLimitsCard }
                    windDownCard
                    honestyCard
                }
            }
        }
        .pagePicture("alarm.fill", accent: "moon.fill", tint: StrandPalette.restColor)
        .onAppear(perform: unifyWakeTimesOnce)
        .alert(String(localized: "Notifications are off"), isPresented: $showNotifDeniedAlert) {
            Button(String(localized: "Open Settings")) { Self.openNotificationSettings() }
            Button(String(localized: "Not now"), role: .cancel) {}
        } message: {
            Text("Turn on notifications for NOOP in Settings to get your wind-down reminder.")
        }
    }

    /// Deep-link to the OS notification settings so a user who denied can flip it back on — the system
    /// permission dialog only appears once, so Settings is the only recovery path.
    private static func openNotificationSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #elseif os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    // A small Rest-tinted hero — the wind-down readout as a clean time pairing (wind-down → wake)
    // over a scenic Rest backdrop, so a glance gives the night's shape. It's about winding down to
    // sleep, so it reads in the Rest world (indigo) rather than the brand-green chrome below.
    private static var forge: Bool { NoopVisualStyle.skin == .forge }

    private var windowHero: some View {
        ZStack {
            if Self.forge {
                FrostedCardSurface(cornerRadius: NoopMetrics.cardRadius)
            } else {
                ScenicHeroBackground(domain: .rest)
                    .clipShape(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 12) {
                if Self.forge {
                    // The next wake is the page's answer, as large as it can be.
                    Text(timeLabel(nextWakeMinutes))
                        .font(StrandFont.rounded(56, weight: .bold).monospacedDigit())
                        .foregroundStyle(StrandPalette.textPrimary)
                } else {
                Text("Tonight").strandOverline()
                // Both figures resolve the NEXT wake, per-day override included, so a Saturday lie-in
                // shows Saturday's pair rather than the base time or a blank.
                let wake = nextWakeMinutes
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    heroTime(label: "Wind down",
                             time: windDownOn ? timeLabel(WindDownNudge.nudgeMinuteOfDay(forWake: wake)) : "—",
                             tint: StrandPalette.restColor)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(StrandPalette.textTertiary)
                        .accessibilityHidden(true)
                    // Named "Usual wake", not "Wake": it is the schedule's time, and whether anything
                    // actually wakes you then depends on the strap alarm, which the countdown answers.
                    heroTime(label: "Usual wake",
                             time: timeLabel(wake),
                             tint: StrandPalette.restBright)
                    // The alarm is deliberately NOT a third figure on this arrow. The arrow is an
                    // arithmetic pair (the nudge is derived from the wake time); the alarm only buzzes at
                    // that time on the days it is on. It gets the countdown block below instead, which
                    // states exactly when it next fires.
                    Spacer(minLength: 0)
                }
                }
                // How long until it actually goes off. "10:00" does not say whether that is nine hours
                // away or thirty-three, which is the thing you want at a glance. It lives HERE rather
                // than beside the picker in the card below: that spot is six rows into the second card,
                // under a four-line paragraph, so you only meet it once you are already editing the
                // alarm. The hero is where the eye lands. Exactly one countdown on the screen, because
                // two live ones start the next "which of these is the real one" question, which is the
                // question this whole screen exists to stop.
                //
                // Re-rendered once a minute rather than computed at view build, since a countdown frozen
                // at whatever it read when the screen opened is worse than none. The TimelineView wraps
                // ONLY this line, so the 60s tick cannot re-render the rest of the screen.
                TimelineView(.periodic(from: .now, by: 60)) { tick in
                    if let countdown = strapAlarmCountdown(from: tick.date) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(countdown)
                                .font(StrandFont.number(22))
                                .foregroundStyle(StrandPalette.accent)
                                .fixedSize(horizontal: false, vertical: true)
                            // The absolute companion, the way a phone's clock app pairs them: the
                            // countdown is the glance, the stamp is what you check when it matters. It
                            // carries the DATE, which is the half that actually settles "tonight or
                            // tomorrow" and which a bare time never can.
                            if let stamp = nextStrapAlarmStamp(from: tick.date) {
                                Text(stamp)
                                    .font(StrandFont.footnote)
                                    .foregroundStyle(StrandPalette.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if Self.forge {
                    if windDownOn {
                        HStack {
                            Label("Wind down", systemImage: "moon.zzz.fill")
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textSecondary)
                            Spacer()
                            Text(timeLabel(WindDownNudge.nudgeMinuteOfDay(forWake: nextWakeMinutes)))
                                .font(StrandFont.number(17).monospacedDigit())
                                .foregroundStyle(StrandPalette.textPrimary)
                        }
                    } else {
                        Text("Usual wake").font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                    }
                } else {
                Text(windDownOn
                     ? "A calm nudge \(WindDownNudge.offsetHoursMinutes.hours)h \(WindDownNudge.offsetHoursMinutes.minutes)m before your usual wake time."
                     : "Turn on the wind-down reminder below to land at your usual wake time rested.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
        }
        .accessibilityElement(children: .combine)
    }

    private func heroTime(label: LocalizedStringKey, time: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).strandOverline()
            Text(time)
                .font(StrandFont.number(28))
                .foregroundStyle(tint)
        }
    }

    // #34: shown ONLY when the strap has repeatedly reported back a different alarm time than we sent —
    // i.e. its firmware is refusing the write (a reset/corrupted clock/alarm register). Gated on the alarm
    // being on and a rejection STREAK (≥2) so a one-off readback quirk never nags. Actionable without
    // leaving NOOP: Devices › Restart strap reboots it (#166), and a reconnect re-sends the clock; the
    // phone Clock alarm covers the gap meanwhile. It used to send the wearer to the official WHOOP app,
    // which pulls a firmware update on connect and can leave the strap unusable here.
    @ViewBuilder private var strapRejectedCard: some View {
        if behavior.smartAlarmEnabled && alarmRejectStreak >= 2 {
            StrandCard(padding: 20) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(StrandPalette.statusWarningForeground)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your strap isn't accepting the alarm")
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text("The strap keeps reporting a different time than NOOP sends, so its firmware alarm won't fire at your wake time — usually a strap whose clock or alarm has reset. Restart the strap from Devices, or fully charge it and reconnect; keep your phone's Clock alarm as your wake until it takes.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // The cases in which an armed strap alarm does not wake anyone, each one something the arming code
    // actually does (BLEManager.armStrapAlarm / AppModel.applySmartAlarm), not a guess about firmware:
    // - the alarm is one absolute instant, sent when the strap connects (connectSettled) or on a change;
    //   a strap that is out of reach in between keeps no alarm or the one that already rang;
    // - only a WHOOP 4.0 is asked what it stored (GET_ALARM_TIME), and the rejected card above appears
    //   when it keeps reporting another time; a 5/MG is not asked, so its refusal cannot be seen;
    // - an empty strap cannot buzz, and a buzz off the wrist is felt by nobody.
    // Shown only while the alarm is on and will be armed: a 5/MG without Protocol probes already reads
    // "not armed" in the card above, and listing exceptions to an alarm that is not set would mislead.
    private var strapAlarmLimitsCard: some View {
        StrandCard(padding: Self.forge ? 16 : 20) {
            VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                if !Self.forge {
                    Text("When the strap will not wake you")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                }
                strapAlarmLimit(symbol: "antenna.radiowaves.left.and.right.slash",
                                title: "It never reached the strap",
                                detail: "The strap holds one wake at a time and gets it from NOOP when it connects. If it stays out of reach of this phone from the moment you set or change the alarm until your wake time, it does not get that wake.")
                if model.whoop5Detected {
                    strapAlarmLimit(symbol: "questionmark.circle",
                                    title: "The strap did not keep the time",
                                    detail: "A 5.0 or MG strap is not asked what it stored, so NOOP cannot tell whether it kept your wake time.")
                } else {
                    strapAlarmLimit(symbol: "clock.badge.exclamationmark",
                                    title: "The strap did not keep the time",
                                    detail: "Each time NOOP sends your wake time it asks the strap what it stored. If the strap keeps answering with another time or none, a warning appears on this page.")
                }
                strapAlarmLimit(symbol: "battery.0",
                                title: "The battery runs empty",
                                detail: "A strap with no charge cannot buzz. Charge it before bed when it is low.")
                strapAlarmLimit(symbol: "hand.raised.slash",
                                title: "It is not on your wrist",
                                detail: "The buzz is the only signal, and you will not feel it from the bedside table.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func strapAlarmLimit(symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space3) {
            Image(systemName: symbol)
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(detail)
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // The up-front, honest note about the difference between the strap's silent buzz (above) and a loud
    // phone wake. The strap alarm is real, but it's a gentle wrist buzz, not a sound, so we say plainly
    // to keep a backup, and that the louder smart wake lives on Android.
    @ViewBuilder private var honestyCard: some View {
        if Self.forge {
            Text("The wake-alarm above buzzes your wrist from the strap's own firmware. It can't sound a loud alarm. We also schedule a backup notification at your wake time, but a sideloaded app can't sound a guaranteed wake on this device (that needs a critical-alert permission this build doesn't have), so Focus or silent mode can still mute it. Keep your phone's built-in Clock alarm as your real backup. NOOP's phone-based smart wake (light-sleep detection) is available on the Android app.")
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, NoopMetrics.space2)
        } else {
        StrandCard(padding: 20) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bell.slash")
                    .foregroundStyle(StrandPalette.statusWarningForeground)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("The strap alarm is a silent buzz, not a sound")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text("The wake-alarm above buzzes your wrist from the strap's own firmware. It can't sound a loud alarm. We also schedule a backup notification at your wake time, but a sideloaded app can't sound a guaranteed wake on this device (that needs a critical-alert permission this build doesn't have), so Focus or silent mode can still mute it. Keep your phone's built-in Clock alarm as your real backup. NOOP's phone-based smart wake (light-sleep detection) is available on the Android app.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        }
    }

    // MARK: - Strap silent wake-alarm (#766, moved here from Automations)

    // The strap's own firmware alarm: a silent wrist buzz at the chosen time, armed over BLE so it fires
    // even if the phone is asleep or NOOP is closed. Lifted verbatim (behaviour intact) out of
    // AutomationsView.alarmCard so users stop conflating it with the wind-down reminder below.
    private var strapAlarmCard: some View {
        StrandCard(padding: Self.forge ? 16 : 20, tint: behavior.smartAlarmEnabled && !Self.forge ? StrandPalette.accent : nil) {
            VStack(alignment: .leading, spacing: 16) {
                if !Self.forge {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Morning").strandOverline()
                    HStack(spacing: 10) {
                        Image(systemName: "alarm.fill")
                            .appleInspiredMenuIcon("alarms")
                            .accessibilityHidden(true)
                        Text("Strap wake-alarm")
                            .font(StrandFont.title2)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                }
                }

                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Wake me with a strap buzz")
                            .font(StrandFont.body)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text(Self.forge ? "Arms the strap to buzz at your wake time, even if NOOP is closed." : "Arms the strap to buzz at your wake time, even if NOOP is closed. Sends the exact alarm command the official app sends, confirmed buzzing on a real WHOOP 4.0 (community wire capture + on-device test, #535). Keep a backup alarm for anything you truly can't miss.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Toggle("", isOn: $behavior.smartAlarmEnabled)
                        .labelsHidden().toggleStyle(.switch).appleInspiredTint("alarms")
                        .accessibilityLabel("Wake me with a strap buzz")
                }
                .frame(minHeight: 42)

                // The time itself lives in the wake-time card above, shared with the reminder. This card
                // only decides WHETHER and on which days the strap buzzes at it.
                if behavior.smartAlarmEnabled {
                    #if os(iOS)
                    Divider().overlay(StrandPalette.hairline)
                    followPhoneAlarmSection
                    #endif
                    if !followsPhoneAlarm {
                        Divider().overlay(StrandPalette.hairline)
                        alarmWeekdayPicker
                        Divider().overlay(StrandPalette.hairline)
                        skipNextAlarmRow
                    }
                    // #864: a WHOOP 5/MG only arms its firmware alarm when Protocol probes is on (see
                    // BLEManager.armStrapAlarm, which logs "not armed" and returns otherwise). Without this
                    // branch the card claimed "Armed on the strap itself" to a 5/MG owner whose strap was
                    // NOT armed, an honest-data violation (reporter: 5/MG, Experimental off, never buzzed).
                    // Mirrors the Android SmartAlarmScreen StrapAlarmCard wording exactly. The else copy
                    // was truth-synced once a real 4.0 wake was confirmed (PR #535: official-app wire
                    // capture + on-device buzz by the capture author); 5/MG remains experimental, so this
                    // gated branch keeps its backup-alarm wording.
                    if model.whoop5Detected && !PuffinExperiment.isEnabled {
                        Text("WHOOP 5/MG strap alarms require Protocol probes (Test Centre → 5/MG protocol diagnostics). Your wake time is saved, but the strap is not armed yet. Keep a backup alarm.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.statusWarningForeground)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if model.whoop5Detected {
                        // 5/MG with Protocol probes ON: the rev-4 command arms the strap. One wake was
                        // captured on an MG (#864) and one reported on a 5.0 without a log (#2464);
                        // neither repeated, so the copy simplifies both to "reported" and promises none.
                        Text("The strap buzzes at your wake time. This works on many 5.0 and MG straps but is not certain yet, so keep a second alarm for anything you cannot miss.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        if !Self.forge {
                        Text("Armed on the strap itself, so it can buzz at your wake time even if your phone is asleep or NOOP is closed. Sends the exact alarm command the official app sends, confirmed buzzing on a real WHOOP 4.0 (community wire capture + on-device test, #535). Keep a backup alarm for anything you truly can't miss.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        // #1706: ask the strap what it actually has stored. The readback was otherwise
                        // only reachable by ARMING, so anyone whose alarm is off could not produce the
                        // frame that explains a wrong reported time.
                        //
                        // Shown unconditionally, where the Android twin hides it until bonded. That is a
                        // deliberate platform difference, not drift: the Android card already observes
                        // LiveState, so gating there is free, while this view does not — and pulling
                        // `live` in would re-render the whole alarm screen on every 1 Hz HR tick, which
                        // this codebase keeps parent views clear of on purpose. `getStrapAlarm` no-ops
                        // and logs when nothing is connected, so the worst case is one ignored write.
                        Divider().overlay(StrandPalette.hairline)
                        Button {
                            model.ble.getStrapAlarm()
                        } label: {
                            Text("Check what the strap has stored")
                        }
                        .buttonStyle(NoopButtonStyle(.secondary, fullWidth: true))
                        Text("The answer from the strap appears in your strap log and debug export, with the raw bytes it replied with.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .onChangeCompat(of: behavior.smartAlarmEnabled) { _ in model.applySmartAlarm() }
            // Deselecting a day leaves its per-day time alone: the reminder still fires that evening and
            // still reads it, and the time is back as it was if the day is selected again.
            .onChangeCompat(of: behavior.smartAlarmWeekdays) { _ in model.applySmartAlarm() }
            .onChangeCompat(of: behavior.smartAlarmFollowsPhone) { _ in model.applySmartAlarm() }
        }
    }

    /// "Skip next alarm" (from Aura): passes over the one coming fire and keeps the alarm on, so a day off does not
    /// mean switching the alarm off and forgetting to switch it back. Undo puts the skipped fire back.
    @ViewBuilder private var skipNextAlarmRow: some View {
        let now = Date()
        if skippedFireEpoch > now.timeIntervalSince1970 {
            let skipped = Date(timeIntervalSince1970: skippedFireEpoch)
            VStack(alignment: .leading, spacing: 8) {
                Text("Skipped: \(NextStrapAlarm.Style.app.format(skipped, skeleton: "EEE d MMM"))")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    SmartAlarmSkip.clear()
                    skippedFireEpoch = 0
                    model.applySmartAlarm()
                } label: {
                    Text("Undo skip")
                }
                .buttonStyle(NoopButtonStyle(.secondary, fullWidth: true))
            }
        } else if let next = nextStrapAlarm(from: now) {
            Button {
                SmartAlarmSkip.skip(next)
                skippedFireEpoch = next.timeIntervalSince1970
                model.applySmartAlarm()
            } label: {
                Text("Skip next alarm")
            }
            .buttonStyle(NoopButtonStyle(.secondary, fullWidth: true))
            .accessibilityHint(Text("The alarm stays on and wakes you again the time after."))
        }
    }

    #if os(iOS)
    /// "Use the phone's alarm": the strap buzzes at the phone's next alarm instead of the schedule, so the wearer
    /// sets one alarm. An iPhone does not let apps read its alarms, so a personal Shortcuts automation hands the time
    /// over through `SetStrapAlarmIntent`; the steps to build it sit right here. When it is on, the hero's date line
    /// says the time is the phone's; this section never repeats the time.
    @ViewBuilder private var followPhoneAlarmSection: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Use the phone's alarm")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text("The strap buzzes when your phone's next alarm goes off, so you only set one alarm. If no alarm is set on your phone, the strap stays quiet.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $behavior.smartAlarmFollowsPhone)
                .labelsHidden().toggleStyle(.switch).appleInspiredTint("alarms")
                .accessibilityLabel("Use the phone's alarm")
        }
        .frame(minHeight: 42)
        if behavior.smartAlarmFollowsPhone {
            if resolvedStrapAlarm(from: Date()).fire == nil {
                Text("NOOP has no phone alarm right now, so the strap stays quiet.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.statusWarningForeground)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                    Text("Your iPhone does not let apps read its alarms, so a Shortcuts automation hands the time to NOOP each evening.")
                    Text("1. In the Shortcuts app, open Automation and add an automation that runs every evening, for example at 21:00. Let it run without asking.")
                    Text("2. Add the Clock action \"Get All Alarms\" and pick the alarm you wake up to.")
                    Text("3. Add NOOP's \"Set Strap Alarm\" action with that alarm's time. On nights without an alarm, use \"Clear Strap Alarm\" instead.")
                }
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, NoopMetrics.space2)
            } label: {
                Text("How to set it up")
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .tint(StrandPalette.textSecondary)
        }
    }
    #endif

    /// The one wake schedule on this screen: a base time plus optional per-day times.
    ///
    /// The strap alarm and the wind-down reminder used to hold a time each, and the two routinely
    /// disagreed: a reporter asked outright which one would wake them. Both features now read this card,
    /// so there is one time to set and one answer. It is shown whatever either switch says, because the
    /// reminder alone needs a wake time just as much as the alarm does.
    private var wakeScheduleCard: some View {
        StrandCard(padding: Self.forge ? 16 : 20) {
            VStack(alignment: .leading, spacing: 16) {
                if !Self.forge {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Schedule").strandOverline()
                    HStack(spacing: 10) {
                        Image(systemName: "sunrise.fill")
                            .foregroundStyle(StrandPalette.restBright)
                            .accessibilityHidden(true)
                        Text("Wake time")
                            .font(StrandFont.title2)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                }
                }

                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your usual wake time")
                            .font(StrandFont.body)
                            .foregroundStyle(StrandPalette.textPrimary)
                        // Says when this time wakes anybody, beside the picker people actually read.
                        Text(followsPhoneAlarm
                             ? "The wind-down reminder uses this time. Your strap alarm follows your phone's alarm instead."
                             : "Your strap alarm and the wind-down reminder both use this time. It only wakes you when the strap alarm is on.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    DatePicker("", selection: wakeBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.compact)
                        .accessibilityLabel("Your usual wake time")
                }
                .frame(minHeight: 42)

                Divider().overlay(StrandPalette.hairline)
                perDaySection
            }
            // The reminder keeps its own copy of the base time; mirror every change so the two never
            // drift apart again.
            .onChangeCompat(of: behavior.smartAlarmMinutes) { minutes in
                WindDownNudge.setWakeMinutes(minutes)
                rearmStrapAlarmIfOn()
            }
        }
    }

    private var windDownCard: some View {
        // Rest-tinted when armed so the active state reads in the sleep world; neutral when off.
        StrandCard(padding: Self.forge ? 16 : 20, tint: windDownOn && !Self.forge ? StrandPalette.restColor : nil) {
            VStack(alignment: .leading, spacing: 16) {
                if !Self.forge {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Evening").strandOverline()
                    HStack(spacing: 10) {
                        Image(systemName: "moon.zzz.fill")
                            .foregroundStyle(StrandPalette.restColor)
                            .accessibilityHidden(true)
                        Text("Wind-down nudge")
                            .font(StrandFont.title2)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                }
                }

                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remind me to wind down")
                            .font(StrandFont.body)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text("A calm evening reminder, timed from your wake time and usual sleep need. It's a suggestion, not an alarm.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Toggle("", isOn: $windDownOn)
                        .labelsHidden().toggleStyle(.switch).appleInspiredTint("alarms")
                        .accessibilityLabel("Remind me to wind down")
                        .onChangeCompat(of: windDownOn) { on in
                            WindDownNudge.setEnabled(on) { outcome in
                                // Denied at the OS level: the reminder can never fire, so reflect reality
                                // (revert the switch) and surface the path to Settings.
                                if outcome == .denied {
                                    windDownOn = false
                                    showNotifDeniedAlert = true
                                }
                            }
                        }
                }
                .frame(minHeight: 42)

                if windDownOn {
                    Divider().overlay(StrandPalette.hairline)
                    // The next reminder, from the same next wake the hero shows, so a day with its own
                    // time reads that day's reminder rather than the base one.
                    Text("You'll be reminded around \(timeLabel(WindDownNudge.nudgeMinuteOfDay(forWake: nextWakeMinutes))).")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                    // Answers "so what actually wakes me?" where a reminder could be mistaken for it.
                    // Only shown when there IS a strap alarm to name.
                    if let next = nextStrapAlarmLabel {
                        Text("Your strap alarm is what wakes you, next on \(next).")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // PR#554 — per-day wake overrides. A toggle reveals a per-weekday editor; with it off (or no override set)
    // every day uses the single wake time above. All seven days are listed whatever the alarm's weekdays:
    // the reminder fires every evening, so a day the strap does not buzz can still need its own time.
    @ViewBuilder private var perDaySection: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Different wake time per day")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text("Set a wake time for specific days (a lie-in at the weekend, say). These times move your strap alarm AND the evening reminder on those days.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $perDayOn)
                .labelsHidden().toggleStyle(.switch).appleInspiredTint("alarms")
                .accessibilityLabel("Different wake time per day")
                .onChangeCompat(of: perDayOn) { on in
                    // Turning the section OFF clears every override; turning it ON only reveals the editor.
                    if !on {
                        for weekday in 1...7 { WindDownNudge.setWakeOverride(weekday: weekday, minutes: nil) }
                        overrides = [:]
                        // #1864: re-arm the strap alarm + backup notification so they drop the per-day
                        // times and revert to the single default, matching the wind-down nudge's revert.
                        rearmStrapAlarmIfOn()
                    }
                }
        }
        .frame(minHeight: 42)

        if perDayOn {
            VStack(spacing: 6) {
                ForEach(Self.weekdayOrder, id: \.self) { weekday in
                    weekdayOverrideRow(weekday)
                }
            }
            .padding(.top, 4)
            Text("Days you leave alone use the usual wake time above.")
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// When the strap alarm will next actually buzz, as a localised weekday and time, or nil when there
    /// is no alarm to name.
    ///
    /// Deliberately the NEXT FIRE rather than `smartAlarmMinutes`. With a per-day override set there is no
    /// single alarm time to state, and naming the base one would be wrong on exactly the days the reporter
    /// had changed: their Saturday override reads 20:30 while the base reads 10:00. A line that answers
    /// "what wakes me" has to be right on every day, or it is one more thing on this screen to misread.
    /// `nextSmartAlarmDate` is the same pure resolver `applySmartAlarm` arms the strap from, so this cannot
    /// drift from what the strap is actually told.
    ///
    /// Like every time on this screen it follows the Clock setting, through `NextStrapAlarm.Style`.
    private var nextStrapAlarmLabel: String? {
        guard let next = nextStrapAlarm() else { return nil }
        return NextStrapAlarm.Style.app.format(next, skeleton: "EEEE")
    }

    /// Whether switching the alarm on actually arms anything that will go off.
    ///
    /// A WHOOP 5/MG arms its firmware alarm only with Experimental on: `BLEManager.armStrapAlarm` logs
    /// "not armed" and returns otherwise. That is the #864 case, reported by a 5/MG owner whose strap
    /// never buzzed while this card told them it was armed, and the card carries a warning for it.
    ///
    /// A countdown is a promise, so it must not be made for an alarm that will not exist. On macOS there
    /// is not even a fallback to fall back to: `scheduleSmartAlarmBackupNotification` is `#if os(iOS)`
    /// with no `#else`, so in that state nothing whatsoever happens at the chosen time. Saying "Alarm in
    /// 18 hours" directly above the line admitting the strap is NOT armed would reintroduce the exact
    /// honesty bug one row up from its own fix.
    ///
    /// A strap that is merely disconnected is NOT excluded here: `armStrapAlarm` queues and arms on
    /// reconnect, so the alarm is real and the countdown to it is true.
    private var strapAlarmWillArm: Bool {
        NextStrapAlarm.willArm(whoop5Detected: model.whoop5Detected)
    }

    /// The one moment every alarm readout on this screen is derived from, or nil when nothing will fire.
    ///
    /// Single funnel on purpose. This resolver was called from three places, each repeating the gate and
    /// the argument list, which is three chances for one of them to drift from what the strap is actually
    /// armed with. `nextSmartAlarmDate` is the same pure function `applySmartAlarm` arms from, and the
    /// overrides go in so a day with its own time resolves to THAT time.
    ///
    /// `from` is a parameter so the ticking countdown re-resolves against the clock it is given rather
    /// than a `Date()` captured somewhere else.
    private func nextStrapAlarm(from now: Date = Date()) -> Date? {
        resolvedStrapAlarm(from: now).fire
    }

    /// The next fire with where its time came from ("Use the phone's alarm"), from the same resolver.
    private func resolvedStrapAlarm(from now: Date) -> NextStrapAlarm.Resolved {
        NextStrapAlarm.resolve(enabled: behavior.smartAlarmEnabled, willArm: strapAlarmWillArm,
                               minutes: behavior.smartAlarmMinutes, weekdays: behavior.smartAlarmWeekdays,
                               overrides: overrides, followsPhone: followsPhoneAlarm,
                               phoneAlarmEpoch: behavior.phoneAlarmEpoch, from: now)
    }

    /// "Use the phone's alarm" is an iPhone setting: a Mac has no phone alarm to follow.
    private var followsPhoneAlarm: Bool {
        #if os(iOS)
        behavior.smartAlarmFollowsPhone
        #else
        false
        #endif
    }

    /// The next alarm as a weekday, date and time: "Mon 21 Sep 10:28".
    ///
    /// The absolute companion to the countdown, the way a phone's clock app pairs them. "In 17 hours" is
    /// what you want at a glance; the stamp underneath is what you check when the answer matters, and it
    /// carries the DATE, which is what actually settles "tonight or tomorrow".
    ///
    /// Takes the SAME clock the countdown was resolved from. Reading `Date()` here instead would give the
    /// two lines two clocks up to a tick apart, and `nextSmartAlarmDate` returns the next strictly-future
    /// fire: straddle that moment and the countdown says "less than a minute" while the stamp names
    /// tomorrow. Two lines disagreeing about one fact is the exact defect this screen exists to remove.
    ///
    /// The one place the screen says where the time came from when it is the phone's alarm, so the source is
    /// stated once, beside the moment it explains.
    private func nextStrapAlarmStamp(from now: Date = Date()) -> String? {
        let resolved = resolvedStrapAlarm(from: now)
        guard let fire = resolved.fire else { return nil }
        let stamp = NextStrapAlarm.Style.app.format(fire, skeleton: "EEE d MMM")
        return resolved.source == .phone ? String(localized: "\(stamp), from your phone alarm") : stamp
    }

    /// How long until the strap alarm next buzzes, as "18 hours, 6 minutes", or nil when no alarm is set.
    ///
    /// A wall-clock time answers "when", but not "is that tonight or tomorrow", which is the question an
    /// alarm actually raises when you are looking at it in the evening. Resolved through the same
    /// `nextSmartAlarmDate` the strap is armed from, so a per-day override counts down to ITS time.
    ///
    /// `DateComponentsFormatter` rather than hand-built text because the unit words pluralise differently
    /// per language, and an app that ships nine of them should not be writing "1 hours".
    private func strapAlarmCountdown(from now: Date) -> String? {
        guard let next = nextStrapAlarm(from: now) else { return nil }
        let seconds = next.timeIntervalSince(now)
        // Under a minute there is no useful number left, and "in 0 minutes" reads like a bug.
        guard seconds >= 60 else { return String(localized: "Alarm in less than a minute") }
        let formatter = DateComponentsFormatter()
        formatter.calendar = {
            var cal = Calendar.current
            cal.locale = AppLanguage.activeLocale
            return cal
        }()
        formatter.unitsStyle = .full
        // Days included because a weekday-restricted alarm can be up to a week out, and "151 hours" is
        // not an answer. Leading zero units are dropped, so a same-day alarm stays "18 hours, 6 minutes".
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.zeroFormattingBehavior = .dropAll
        formatter.maximumUnitCount = 3
        guard let span = formatter.string(from: seconds), !span.isEmpty else { return nil }
        return String(localized: "Alarm in \(span)")
    }

    /// The wake minute of the next wake from now, per-day override included. Drives the hero pair and the
    /// reminder line, so both describe the same night.
    private var nextWakeMinutes: Int {
        let weekday = Self.nextWakeWeekday(base: behavior.smartAlarmMinutes, overrides: overrides, now: Date())
        return overrides[weekday] ?? behavior.smartAlarmMinutes
    }

    /// The Calendar weekday (1=Sun…7=Sat) of the next wake: today's while its wake time is still ahead,
    /// otherwise tomorrow's. Pure so the edge around the wake minute is unit-testable.
    nonisolated static func nextWakeWeekday(base: Int, overrides: [Int: Int], now: Date,
                                            calendar: Calendar = .current) -> Int {
        let today = calendar.component(.weekday, from: now)
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return minute < (overrides[today] ?? base) ? today : today % 7 + 1
    }

    /// Older builds stored the alarm's time and the reminder's wake time separately. This picks the one
    /// the user was actually relying on, for the one-time merge into a single schedule: the reminder's when
    /// only the reminder was on, otherwise the alarm's, because that is the time that wakes them.
    nonisolated static func unifiedWakeMinutes(alarmMinutes: Int, alarmEnabled: Bool,
                                               reminderMinutes: Int, reminderEnabled: Bool) -> Int {
        reminderEnabled && !alarmEnabled ? reminderMinutes : alarmMinutes
    }

    /// Runs the merge above once per install. Only the copy that loses changes, and with the alarm on the
    /// alarm's copy always wins, so this can never re-time a strap alarm that is armed.
    private func unifyWakeTimesOnce() {
        let doneKey = "alarm.wakeTimesUnified"
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        let minutes = Self.unifiedWakeMinutes(alarmMinutes: behavior.smartAlarmMinutes,
                                              alarmEnabled: behavior.smartAlarmEnabled,
                                              reminderMinutes: WindDownNudge.wakeMinutes,
                                              reminderEnabled: WindDownNudge.isEnabled)
        if behavior.smartAlarmMinutes != minutes { behavior.smartAlarmMinutes = minutes }
        if WindDownNudge.wakeMinutes != minutes { WindDownNudge.setWakeMinutes(minutes) }
        UserDefaults.standard.set(true, forKey: doneKey)
    }

    /// Re-arms the strap alarm after a schedule edit, only while it is on. The schedule is now editable
    /// with the alarm off (the reminder uses it too), and `applySmartAlarm` with the alarm off writes a
    /// disable to the strap, which an edit to the reminder's times has no reason to send.
    private func rearmStrapAlarmIfOn() {
        if behavior.smartAlarmEnabled { model.applySmartAlarm() }
    }

    /// One weekday's override row: the day name, the effective wake time (override or default), a picker to
    /// set it, and a clear control shown only when an override exists for that day.
    private func weekdayOverrideRow(_ weekday: Int) -> some View {
        let effective = overrides[weekday] ?? behavior.smartAlarmMinutes
        let hasOverride = overrides[weekday] != nil
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(Self.weekdayName(weekday))
                    .font(StrandFont.subhead)
                    .foregroundStyle(hasOverride ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                // Without this a row reading 13:00 looks like a decision someone made for that day,
                // when it is just the usual wake time showing through. The strap alarm may well fire
                // at a different hour on exactly these days.
                if !hasOverride {
                    Text("no time of its own")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
            .frame(width: 120, alignment: .leading)
            Spacer(minLength: 0)
            if hasOverride {
                Button {
                    WindDownNudge.setWakeOverride(weekday: weekday, minutes: nil)
                    overrides[weekday] = nil
                    // #1864: re-arm so clearing an override reverts that day's wake to the default time
                    // on the strap alarm + backup notification too, not just the wind-down nudge.
                    rearmStrapAlarmIfOn()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StrandPalette.textTertiary)
                        .padding(6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear \(Self.weekdayName(weekday)) override, use the default wake time")
            }
            DatePicker("", selection: overrideBinding(weekday, effective: effective),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
                .accessibilityLabel("\(Self.weekdayName(weekday)) wake time")
        }
        // A day with its own time sits on an inset fill, so the exceptions stand out from the days that
        // just show the usual time through.
        .padding(.horizontal, NoopMetrics.space3)
        .padding(.vertical, NoopMetrics.space1)
        .background {
            if hasOverride {
                RoundedRectangle(cornerRadius: NoopMetrics.space3, style: .continuous)
                    .fill(StrandPalette.surfaceInset)
            }
        }
    }

    /// A binding for one weekday's wake override — reads the effective minute, writes a NEW override (a pick
    /// always sets that day's override) into both the store and the local mirror, rescheduling via the store.
    private func overrideBinding(_ weekday: Int, effective: Int) -> Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = effective / 60
                c.minute = effective % 60
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                let m = (c.hour ?? 7) * 60 + (c.minute ?? 0)
                WindDownNudge.setWakeOverride(weekday: weekday, minutes: m)
                overrides[weekday] = m
                // #1864: re-arm the strap alarm + backup notification so the new per-day time takes
                // effect immediately, not just the wind-down reminder. Without this the override moved
                // only the evening nudge and left the wake on the default time.
                rearmStrapAlarmIfOn()
            }
        )
    }

    /// Full weekday name for a Calendar weekday number (1=Sun…7=Sat).
    private static func weekdayName(_ dow: Int) -> String {
        let names = [String(localized: "Sunday"), String(localized: "Monday"), String(localized: "Tuesday"),
                     String(localized: "Wednesday"), String(localized: "Thursday"), String(localized: "Friday"),
                     String(localized: "Saturday")]
        return (1...7).contains(dow) ? names[dow - 1] : String(localized: "Day \(dow)")
    }

    private func timeLabel(_ minutes: Int) -> String {
        NextStrapAlarm.timeOfDay(minutes: minutes)
    }

    // MARK: - Strap alarm weekday picker (#766, moved here from Automations, behaviour intact)

    private var alarmWeekdayPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(Self.weekdayOrder, id: \.self) { dow in
                    let selected = Self.alarmWeekdayIsSelected(dow, in: behavior.smartAlarmWeekdays)
                    Text(Self.alarmWeekdayInitial(dow))
                        .font(StrandFont.caption)
                        .foregroundStyle(selected ? StrandPalette.surfaceBase : StrandPalette.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(selected ? StrandPalette.accent : StrandPalette.surfaceInset, in: Circle())
                        .contentShape(Circle())
                        .onTapGesture { behavior.smartAlarmWeekdays = Self.alarmToggledWeekday(dow, in: behavior.smartAlarmWeekdays) }
                        .accessibilityLabel(Self.weekdayName(dow))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Text(Self.alarmWeekdaySummary(behavior.smartAlarmWeekdays))
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Bridges the shared wake time (stored as the strap alarm's minutes since midnight) to a DatePicker.
    private var wakeBinding: Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = behavior.smartAlarmMinutes / 60
                c.minute = behavior.smartAlarmMinutes % 60
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                behavior.smartAlarmMinutes = (c.hour ?? 7) * 60 + (c.minute ?? 0)
            }
        )
    }

    // The strap-alarm weekday rules: pure + nonisolated so they stay unit-testable. Kept byte-identical
    // to the originals in AutomationsView (only renamed with an `alarm` prefix to avoid colliding with
    // this view's full-name `weekdayName`).

    /// A day reads as "on" when the set is empty (= every day) or explicitly contains it.
    nonisolated static func alarmWeekdayIsSelected(_ dow: Int, in days: Set<Int>) -> Bool {
        days.isEmpty || days.contains(dow)
    }

    /// Toggle one weekday, normalising "every day" at both ends so the empty set always means every day.
    nonisolated static func alarmToggledWeekday(_ dow: Int, in days: Set<Int>) -> Set<Int> {
        var next: Set<Int>
        if days.isEmpty {
            next = Set(1...7)
            next.remove(dow)
        } else if days.contains(dow) {
            next = days
            next.remove(dow)
        } else {
            next = days
            next.insert(dow)
        }
        return next.count == 7 ? [] : next
    }

    /// Human-readable summary of the selection.
    nonisolated static func alarmWeekdaySummary(_ days: Set<Int>) -> String {
        if days.isEmpty || days.count == 7 { return String(localized: "Every day") }
        if days == Set(2...6) { return String(localized: "Weekdays") }
        if days == Set([1, 7]) { return String(localized: "Weekends") }
        return weekdayOrder.filter { days.contains($0) }.map { alarmWeekdayShort($0) }.joined(separator: ", ")
    }

    /// One-letter day chip. Derived from the localized short name so the initials follow the
    /// language (and Tue/Thu or Sat/Sun never share a single collision-prone key). English output
    /// is byte-identical to the old hardcoded initials.
    private static func alarmWeekdayInitial(_ dow: Int) -> String {
        let short = alarmWeekdayShort(dow)
        return short == "?" ? "?" : String(short.prefix(1))
    }

    nonisolated private static func alarmWeekdayShort(_ dow: Int) -> String {
        switch dow {
        case 1: return String(localized: "Sun")
        case 2: return String(localized: "Mon")
        case 3: return String(localized: "Tue")
        case 4: return String(localized: "Wed")
        case 5: return String(localized: "Thu")
        case 6: return String(localized: "Fri")
        case 7: return String(localized: "Sat")
        default: return "?"
        }
    }
}
