import SwiftUI

// The baseline build deliberately makes no ad requests and has no SDK dependency.
// Production monetization must be enabled only after its app ID, consent flow,
// SDK version and test-device behavior are validated; see docs/ads.md.
struct BannerAdView: View {
    var body: some View { EmptyView() }
}
