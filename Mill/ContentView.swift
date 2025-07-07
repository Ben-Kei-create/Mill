
import SwiftUI

struct ContentView: View {
    @State private var isFlipped = false
    @State private var rotationAngle: Double = 0
    
    // ダミーの単語データ
    @State private var words = [
        ("Apple", "りんご"),
        ("Banana", "バナナ"),
        ("Cherry", "さくらんぼ")
    ]
    @State private var currentIndex = 0

    var body: some View {
        VStack {
            // 上半分: 問題表示エリア
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.white)
                    .shadow(radius: 5)
                Text(words[currentIndex].0) // 問題を表示
                    .font(.largeTitle)
            }
            .padding()
            .rotation3DEffect(
                .degrees(rotationAngle),
                axis: (x: 1.0, y: 0.0, z: 0.0)
            )

            // 下半分: 答え表示エリア
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.white)
                    .shadow(radius: 5)
                Text(isFlipped ? words[currentIndex].1 : "Tap to show answer") // 答えを表示
                    .font(.largeTitle)
            }
            .padding()
            .rotation3DEffect(
                .degrees(isFlipped ? 0 : 180),
                axis: (x: 1.0, y: 0.0, z: 0.0)
            )
        }
        .background(Color(UIColor.systemGray6))
        .edgesIgnoringSafeArea(.all)
        .onTapGesture {
            handleTap()
        }
    }

    func handleTap() {
        if isFlipped {
            // 答えが表示されている状態から次の問題へ
            withAnimation(.easeInOut(duration: 0.5)) {
                rotationAngle += 180
            }
            // アニメーションの完了を待ってインデックスを更新
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                currentIndex = (currentIndex + 1) % words.count
                isFlipped = false
            }
        } else {
            // 問題が表示されている状態から答えを表示
            withAnimation(.easeInOut(duration: 0.5)) {
                isFlipped = true
            }
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
