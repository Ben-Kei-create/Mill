
import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \.createdAt) private var words: [Word]
    
    @State private var newQuestion = ""
    @State private var newAnswer = ""
    
    var body: some View {
        NavigationView {
            VStack {
                // 新しい単語の追加フォーム
                HStack {
                    TextField("New Question", text: $newQuestion)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    TextField("New Answer", text: $newAnswer)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button(action: addWord) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title)
                            .foregroundColor(.green)
                    }
                    .disabled(newQuestion.isEmpty || newAnswer.isEmpty)
                }
                .padding()
                
                // 単語リスト
                List {
                    ForEach(words) { word in
                        HStack {
                            Text(word.question)
                            Spacer()
                            Text(word.answer)
                                .foregroundColor(.gray)
                        }
                    }
                    .onDelete(perform: deleteWords)
                }
            }
            .navigationTitle("Word List")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    EditButton()
                }
            }
        }
    }
    
    private func addWord() {
        withAnimation {
            let word = Word(question: newQuestion, answer: newAnswer)
            modelContext.insert(word)
            newQuestion = ""
            newAnswer = ""
        }
    }
    
    private func deleteWords(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                modelContext.delete(words[index])
            }
        }
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
            .modelContainer(for: Word.self, inMemory: true)
    }
}
