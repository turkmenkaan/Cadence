import AuthenticationServices
import SwiftUI

struct WelcomeView: View {
    var onTrySample: (Activity) -> Void
    @Environment(ActivityStore.self) private var store
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var isConnecting = false
    @State private var connectError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(Theme.accent)
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                    )
                    .accessibilityHidden(true)
                Text("Cadence").font(Theme.display(20))
            }

            SampleCardStack(activity: store.activities.first(where: { $0.kind == .run }))
                .frame(maxWidth: .infinity)
                .frame(height: 280)

            VStack(alignment: .leading, spacing: 12) {
                Text("Turn every run into something worth posting")
                    .font(Theme.display(30))
                    .tracking(-0.6)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Pull your activities from Strava and drop your pace, route and splits onto a photo in seconds.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(3)
            }

            Spacer(minLength: 0)

            VStack(spacing: 8) {
                if let message = connectError ?? store.notice {
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.heart)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 4)
                }
                // Placeholder: the real app must use Strava's official button image.
                Button(action: connect) {
                    if isConnecting {
                        ProgressView().tint(.white)
                    } else {
                        Text("Connect with Strava")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(fill: Theme.strava, label: .white))
                .disabled(isConnecting)
                Button("Try it with a sample run") {
                    if let sample = store.activities.first { onTrySample(sample) }
                }
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .disabled(store.activities.isEmpty)
                Text("Powered by Strava")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Theme.ground)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func connect() {
        connectError = nil
        isConnecting = true
        Task {
            defer { isConnecting = false }
            do {
                try await store.connect { url, scheme in
                    try await webAuthenticationSession.authenticate(using: url, callbackURLScheme: scheme,
                                                                    preferredBrowserSession: .shared)
                }
            } catch ASWebAuthenticationSessionError.canceledLogin {
                // The person closed Strava's page: nothing to say.
            } catch {
                connectError = ActivityStore.message(for: error)
            }
        }
    }
}

/// Two tilted cards that show what a finished graphic looks like.
private struct SampleCardStack: View {
    let activity: Activity?
    @AppStorage(DistanceUnit.storageKey) private var unit: DistanceUnit = .regionDefault

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Theme.raised)
                .frame(width: 190, height: 250)
                .rotationEffect(.degrees(-7))
                .offset(x: -50, y: 10)
            if let activity {
                VStack(alignment: .leading) {
                    HStack {
                        Text(activity.name)
                        Spacer()
                        Text(Format.day(activity.startDateLocal))
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color(hex: 0xC9CCD2))
                    RouteView(coordinates: activity.route, lineWidth: 4)
                        .frame(height: 110)
                        .padding(.vertical, 8)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Format.distance(activity.distance, unit)).font(Theme.display(48))
                        Text(unit.symbol).font(Theme.display(18))
                    }
                    HStack(spacing: 14) {
                        Text(Format.duration(activity.movingTime)).bold() + Text(" time").foregroundStyle(Color(hex: 0xC9CCD2))
                        if let pace = activity.averagePace(unit) {
                            Text(Format.pace(pace)).bold() + Text(" /\(unit.symbol)").foregroundStyle(Color(hex: 0xC9CCD2))
                        }
                    }
                    .font(.system(size: 12))
                    .monospacedDigit()
                }
                .padding(18)
                .frame(width: 210, height: 266, alignment: .top)
                .background(Color(hex: 0x2B3038), in: .rect(cornerRadius: 16))
                .shadow(color: .black.opacity(0.45), radius: 20, y: 20)
                .rotationEffect(.degrees(4))
                .offset(x: 40)
            }
        }
        .accessibilityHidden(true)
    }
}
