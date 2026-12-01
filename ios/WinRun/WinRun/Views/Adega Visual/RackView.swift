import SwiftUI
import SwiftData

private let dourado = Color(red: 0.93, green: 0.75, blue: 0.33)

/// A adega vista de frente: fileiras numeradas, posições com letras, e cada garrafa
/// como o fundo da garrafa na prateleira, na cor do tipo do vinho.
struct RackView: View {
    let cellar: Cellar
    /// garrafas deste vinho ficam em destaque (as outras ficam apagadas)
    var highlightedWine: Wine? = nil
    var selected: BottlePlacement? = nil
    /// destaca os lugares vazios (ao mover ou guardar uma garrafa)
    var showEmptyHints = false
    var onTap: (_ row: Int, _ column: Int, _ placement: BottlePlacement?) -> Void

    private let slot: CGFloat = 40
    private let gap: CGFloat = 9
    private let labelWidth: CGFloat = 22

    var body: some View {
        let porLugar = Dictionary(cellar.placements.map { ("\($0.row)-\($0.column)", $0) },
                                  uniquingKeysWith: { primeiro, _ in primeiro })

        ScrollView([.horizontal, .vertical], showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // letras das posições
                HStack(spacing: gap) {
                    Color.clear.frame(width: labelWidth, height: 1)
                    ForEach(0..<cellar.columns, id: \.self) { c in
                        Text(Cellar.columnLetter(c))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: slot)
                    }
                }
                .padding(.bottom, 8)

                ForEach(0..<cellar.rows, id: \.self) { r in
                    HStack(spacing: gap) {
                        Text("\(r + 1)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: labelWidth)
                        ForEach(0..<cellar.columns, id: \.self) { c in
                            let p = porLugar["\(r)-\(c)"]
                            let destacada = p != nil && highlightedWine != nil
                                && p?.wine?.persistentModelID == highlightedWine?.persistentModelID
                            BottleSlot(
                                wine: p?.wine,
                                isSelected: p != nil && p?.persistentModelID == selected?.persistentModelID,
                                isHighlighted: destacada,
                                isDimmed: highlightedWine != nil && p != nil && !destacada,
                                showEmptyHint: showEmptyHints
                            )
                            .frame(width: slot, height: slot)
                            .contentShape(Circle())
                            .onTapGesture { onTap(r, c, p) }
                            .accessibilityElement()
                            .accessibilityLabel(rotuloAcessivel(r, c, p))
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    // a prateleira
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.14)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: CGFloat(cellar.columns) * slot + CGFloat(cellar.columns - 1) * gap + 8, height: 4)
                        .padding(.leading, labelWidth + gap - 4)
                        .padding(.top, 5)
                        .padding(.bottom, 9)
                }
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.13, green: 0.08, blue: 0.09),
                                                  Color(red: 0.05, green: 0.03, blue: 0.04)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08)))
                    .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
            )
            .padding()
        }
        .sensoryFeedback(.selection, trigger: selected?.persistentModelID)
    }

    private func rotuloAcessivel(_ r: Int, _ c: Int, _ p: BottlePlacement?) -> String {
        let lugar = cellar.positionLabel(row: r, column: c)
        if let nome = p?.wine?.displayName { return "\(lugar): \(nome)" }
        return "\(lugar): vazio"
    }
}

/// Um lugar da adega: garrafa (círculo na cor do vinho) ou vazio.
struct BottleSlot: View {
    let wine: Wine?
    var isSelected = false
    var isHighlighted = false
    var isDimmed = false
    var showEmptyHint = false

    var body: some View {
        ZStack {
            if let wine {
                let cor = wine.wineType.color
                // vidro da garrafa
                Circle()
                    .fill(RadialGradient(colors: [cor.mix(with: .white, by: 0.25), cor, cor.mix(with: .black, by: 0.6)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: 24))
                // fundo côncavo da garrafa
                Circle()
                    .fill(cor.mix(with: .black, by: 0.55))
                    .padding(11)
                Circle()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                // brilho
                Circle()
                    .fill(.white.opacity(0.4))
                    .frame(width: 5, height: 5)
                    .offset(x: -8, y: -9)
            } else {
                Circle().fill(Color.black.opacity(0.5))
                Circle().strokeBorder(
                    showEmptyHint ? Color.accentColor.opacity(0.9) : Color.white.opacity(0.10),
                    style: StrokeStyle(lineWidth: showEmptyHint ? 1.5 : 1, dash: showEmptyHint ? [3, 3] : [])
                )
                if showEmptyHint {
                    Image(systemName: "plus")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tint)
                }
            }

            if isSelected {
                Circle()
                    .stroke(dourado, lineWidth: 3)
                    .padding(-3)
                    .shadow(color: dourado.opacity(0.9), radius: 6)
            } else if isHighlighted {
                Circle()
                    .stroke(dourado, lineWidth: 2.5)
                    .padding(-3)
                    .phaseAnimator([false, true]) { anel, fase in
                        anel
                            .scaleEffect(fase ? 1.12 : 1)
                            .opacity(fase ? 0.35 : 1)
                    } animation: { _ in .easeInOut(duration: 0.9) }
            }
        }
        .opacity(isDimmed ? 0.28 : 1)
        .scaleEffect(isSelected ? 1.1 : 1)
        .animation(.spring(duration: 0.25), value: isSelected)
        .animation(.easeInOut(duration: 0.2), value: isDimmed)
    }
}
