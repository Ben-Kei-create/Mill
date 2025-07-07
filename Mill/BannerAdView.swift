
import SwiftUI
import GoogleMobileAds

// UIKitのGADBannerViewをSwiftUIで使えるようにするためのラッパー
struct BannerAdView: UIViewControllerRepresentable {

    func makeUIViewController(context: Context) -> UIViewController {
        let viewController = UIViewController()
        let bannerView = GADBannerView(adSize: GADAdSizeBanner)
        
        // TODO: Replace with your real AdMob Ad Unit ID
        bannerView.adUnitID = "ca-app-pub-3940256099942544/2934735716" // Test Ad Unit ID
        bannerView.rootViewController = viewController
        viewController.view.addSubview(bannerView)
        viewController.view.frame = CGRect(origin: .zero, size: GADAdSizeBanner.size)
        
        bannerView.load(GADRequest())
        
        return viewController
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
