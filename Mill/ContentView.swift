
import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \.createdAt, order: .reverse) private var words: [Word]
    
    @State private var isFlipped = false
    @State private var rotationAngle: Double = 0
    @State private var currentIndex = 0
    @State private var isShowingSettings = false // 設定画面の表示状態

    var body: some View {
        ZStack(alignment: .top) {
            // 背景色
            Color(UIColor.systemGray6).edgesIgnoringSafeArea(.all)
            
            VStack {
                // 設定画面表示用のタップ領域
                Rectangle()
                    .fill(Color.clear)
                    .frame(height: 100)
                    .onTapGesture {
                        isShowingSettings = true
                    }
                
                if words.isEmpty {
                    // 単語がない場合の表示
                    VStack {
                        Text("No words yet!")
                            .font(.title)
                            .foregroundColor(.gray)
                        Text("Tap the top area to add new words.")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                } else {
                    // 学習カードの表示
                    VStack {
                        // 上半分: 問題表示エリア
                        ZStack {
                            RoundedRectangle(cornerRadius: 20)
                                .fill(Color.white)
                                .shadow(radius: 5)
                            if currentIndex < words.count {
                                Text(words[currentIndex].question)
                                    .font(.largeTitle)
                            }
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
                            if currentIndex < words.count {
                                Text(isFlipped ? words[currentIndex].answer : "Tap to show answer")
                                    .font(.largeTitle)
                            }
                        }
                        .padding()
                        .rotation3DEffect(
                            .degrees(isFlipped ? 0 : 180),
                            axis: (x: 1.0, y: 0.0, z: 0.0)
                        )
                    }
                    .onTapGesture {
                        handleTap()
                    }
                }
                
                Spacer()
                
                // バナー広告
                BannerAdView()
                    .frame(height: 50)
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
        }
        .onChange(of: words) {
            // 単語リストが変更されたら、インデックスをリセット
            if currentIndex >= words.count {
                currentIndex = 0
            }
        }
    }

    func handleTap() {
        guard !words.isEmpty else { return }
        
        if isFlipped {
            // 答えが表示されている状態から次の問題へ
            withAnimation(.easeInOut(duration: 0.5)) {
                rotationAngle += 180
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if !words.isEmpty {
                    currentIndex = (currentIndex + 1) % words.count
                }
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
            .modelContainer(for: Word.self, inMemory: true)
    }
}
