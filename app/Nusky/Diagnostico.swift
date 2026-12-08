// app/Nusky/Diagnostico.swift
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

import SwiftUI
import UIKit

/// Medida de texto para o motor, com CoreText (UIFont), igual à usada na renderização.
private let medirTextoDiagnostico: @convention(c) (UnsafePointer<CChar>?, Float, Int32) -> Float = { texto, tamanho, negrito in
    guard let texto else { return 0 }
    let fonte = negrito != 0
        ? UIFont.boldSystemFont(ofSize: CGFloat(tamanho))
        : UIFont.systemFont(ofSize: CGFloat(tamanho))
    let largura = NSString(string: String(cString: texto)).size(withAttributes: [.font: fonte]).width
    return Float(largura)
}

/// Executa um trabalho e devolve o resultado com o tempo gasto, em segundos.
private func cronometrar<T>(_ trabalho: () -> T) -> (T, Double) {
    let inicio = CFAbsoluteTimeGetCurrent()
    let resultado = trabalho()
    return (resultado, CFAbsoluteTimeGetCurrent() - inicio)
}

/// "0,82 s", com vírgula.
private func formatarSegundos(_ segundos: Double) -> String {
    String(format: "%.2f s", segundos).replacingOccurrences(of: ".", with: ",")
}

/// Número com separador de milhar, no padrão brasileiro.
private func numero(_ valor: Int) -> String {
    let formatador = NumberFormatter()
    formatador.numberStyle = .decimal
    formatador.locale = Locale(identifier: "pt_BR")
    return formatador.string(from: NSNumber(value: valor)) ?? String(valor)
}

// MARK: - Memória

/// Leituras de memória do próprio app. O iOS encerra o app quando o uso (phys_footprint)
/// chega perto do limite; "disponível" diz quanto ainda falta para esse limite.
enum Memoria {
    /// Memória que conta para o limite do iOS, em bytes.
    static func usada() -> UInt64 {
        var info = task_vm_info_data_t()
        var contagem = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let resultado = withUnsafeMutablePointer(to: &info) { ponteiro in
            ponteiro.withMemoryRebound(to: integer_t.self, capacity: Int(contagem)) { inteiros in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), inteiros, &contagem)
            }
        }
        return resultado == KERN_SUCCESS ? UInt64(info.phys_footprint) : 0
    }

    /// Quanto ainda cabe antes de o iOS encerrar o app, em bytes. Zero se o iOS não informar.
    static func disponivel() -> UInt64 {
        UInt64(os_proc_available_memory())
    }

    /// Memória RAM total do aparelho, em bytes.
    static var fisica: UInt64 {
        ProcessInfo.processInfo.physicalMemory
    }

    /// "312,4 MB" ou "1,95 GB", com vírgula.
    static func texto(_ bytes: UInt64) -> String {
        let mb = Double(bytes) / 1_048_576
        if mb >= 1024 {
            return String(format: "%.2f GB", mb / 1024).replacingOccurrences(of: ".", with: ",")
        }
        return String(format: "%.1f MB", mb).replacingOccurrences(of: ".", with: ",")
    }
}

// MARK: - Etapas

enum Etapa: CaseIterable, Hashable {
    case baixar, folhas, scripts, montar, relatorio, janela

    /// Nome curto, embaixo do símbolo.
    var rotulo: String {
        switch self {
        case .baixar: return "Baixar"
        case .folhas: return "Estilos"
        case .scripts: return "Scripts"
        case .montar: return "Montar"
        case .relatorio: return "Relatório"
        case .janela: return "Janela"
        }
    }

    /// Frase mostrada enquanto a etapa roda.
    var titulo: String {
        switch self {
        case .baixar: return "Baixando a página"
        case .folhas: return "Lendo as folhas de estilo"
        case .scripts: return "Lendo scripts e dados"
        case .montar: return "Montando a página e gerando o relatório"
        case .relatorio: return "Gerando o relatório do motor"
        case .janela: return "Testando a janela de desenho"
        }
    }

    /// Nome da linha em TEMPOS DO APP e MEMÓRIA DO APP.
    var linhaTempo: String {
        switch self {
        case .baixar: return "Baixar a página"
        case .folhas: return "Folhas de estilo"
        case .scripts: return "Scripts e dados"
        case .montar: return "Montar a página"
        case .relatorio: return "Relatório do motor (ao mesmo tempo que a montagem)"
        case .janela: return "Teste de janela"
        }
    }

    /// Símbolo do SF Symbols.
    var simbolo: String {
        switch self {
        case .baixar: return "arrow.down.circle"
        case .folhas: return "paintbrush"
        case .scripts: return "chevron.left.forwardslash.chevron.right"
        case .montar: return "rectangle.3.group"
        case .relatorio: return "doc.text"
        case .janela: return "arrow.up.and.down.circle"
        }
    }
}

// MARK: - Scripts e dados

/// Seção SCRIPTS E DADOS: quantos scripts a página tem e quais dados vêm dentro dela.
enum DiagnosticoScripts {
    static func analisar(html: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "<script\\b([^>]*)>([\\s\\S]*?)</script\\s*>",
            options: [.caseInsensitive]
        ) else {
            return "SCRIPTS E DADOS\nNão foi possível ler os scripts."
        }

        let ns = html as NSString
        let achados = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))

        var semSrc = 0
        var bytesSemSrc = 0
        var comSrc: [String] = []
        var blocosJSON = 0
        var bytesJSON = 0
        var nextData: Int? = nil

        for achado in achados {
            let atributos = ns.substring(with: achado.range(at: 1))
            let corpo = ns.substring(with: achado.range(at: 2))
            let tag = "<script" + atributos + ">"
            let bytes = corpo.utf8.count

            if (" " + atributos).range(of: "\\ssrc\\s*=", options: [.regularExpression, .caseInsensitive]) != nil {
                comSrc.append(FolhasExternas.atributo("src", em: tag) ?? "(endereço não legível)")
            } else {
                semSrc += 1
                bytesSemSrc += bytes
            }

            let tipo = (FolhasExternas.atributo("type", em: tag) ?? "").lowercased()
            if tipo == "application/json" || tipo == "application/ld+json" {
                blocosJSON += 1
                bytesJSON += bytes
            }

            if atributos.contains("__NEXT_DATA__") {
                nextData = bytes
            }
        }

        var linhas = [
            "SCRIPTS E DADOS",
            "Scripts na página: \(achados.count)",
            "Sem endereço (código dentro da página): \(semSrc), \(numero(bytesSemSrc)) bytes",
            "Com endereço (arquivo externo): \(comSrc.count)",
            "Blocos JSON (application/json e ld+json): \(blocosJSON), \(numero(bytesJSON)) bytes",
            "__NEXT_DATA__: " + (nextData.map { "sim, \(numero($0)) bytes" } ?? "não")
        ]

        if !comSrc.isEmpty {
            linhas.append("Endereços dos scripts com endereço (até 10):")
            linhas += comSrc.prefix(10).map { "  \($0)" }
            if comSrc.count > 10 {
                linhas.append("  … e mais \(comSrc.count - 10)")
            }
        }
        return linhas.joined(separator: "\n")
    }
}

// MARK: - Dados dentro dos scripts e trechos escondidos

/// Seção DADOS NOS SCRIPTS: procura, sem rodar JavaScript, sinais de dados e de
/// renderização em partes (Next.js e React) dentro do próprio HTML.
enum DiagnosticoDados {
    static func analisar(html: String) -> String {
        var linhas = ["DADOS NOS SCRIPTS"]

        let inline = scriptsInline(html)
        let bytes = inline.reduce(0) { $0 + $1.utf8.count }
        linhas.append("Scripts inline: \(inline.count), \(numero(bytes)) bytes")

        let juntos = inline.joined(separator: "\n")
        linhas.append("Chamadas __next_f.push (dados do Next): \(ocorrencias("__next_f.push", em: juntos))")
        linhas.append("Chamadas $RC (troca de trechos do React): \(ocorrencias("$RC(", em: juntos))")
        linhas.append("Ocorrências de \"model\" nos scripts inline: \(ocorrencias("model", em: juntos.lowercased()))")

        let escondidos = trechosEscondidos(html)
        linhas.append("Elementos com atributo hidden: \(escondidos.count)")
        let maior = escondidos.map { $0.count }.max() ?? 0
        linhas.append("Maior trecho escondido (texto aproximado): \(numero(maior)) caracteres")

        let comTexto = escondidos.filter { !$0.isEmpty }
        if !comTexto.isEmpty {
            linhas.append("Início dos trechos escondidos com texto (até 5):")
            linhas += comTexto.prefix(5).map { "  \"" + String($0.prefix(80)) + "\"" }
        }

        if !inline.isEmpty {
            linhas.append("Início dos scripts inline (até 4):")
            linhas += inline.prefix(4).map { "  " + resumir($0, 100) }
        }
        return linhas.joined(separator: "\n")
    }

    /// Conteúdo de cada <script> sem atributo src.
    private static func scriptsInline(_ html: String) -> [String] {
        guard let regex = try? NSRegularExpression(
            pattern: "<script\\b([^>]*)>([\\s\\S]*?)</script\\s*>",
            options: [.caseInsensitive]
        ) else { return [] }

        let ns = html as NSString
        return regex.matches(in: html, range: NSRange(location: 0, length: ns.length)).compactMap { achado in
            let atributos = ns.substring(with: achado.range(at: 1))
            if (" " + atributos).range(of: "\\ssrc\\s*=", options: [.regularExpression, .caseInsensitive]) != nil {
                return nil
            }
            return ns.substring(with: achado.range(at: 2))
        }
    }

    /// Para cada tag com o atributo hidden (não o da classe CSS), o texto que vem logo depois,
    /// até o próximo <script>. Valor aproximado: pode incluir texto que não está escondido.
    private static func trechosEscondidos(_ html: String) -> [String] {
        guard let tags = try? NSRegularExpression(pattern: "<[a-zA-Z][^>]*>"),
              let aspas = try? NSRegularExpression(pattern: "\"[^\"]*\"|'[^']*'"),
              let atributoHidden = try? NSRegularExpression(pattern: "\\shidden(?=[\\s/>])", options: [.caseInsensitive])
        else { return [] }

        let ns = html as NSString
        var trechos: [String] = []
        for achado in tags.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: achado.range)
            // Tira os valores entre aspas, para que class="... hidden ..." não conte.
            let semAspas = aspas.stringByReplacingMatches(
                in: tag,
                options: [],
                range: NSRange(location: 0, length: (tag as NSString).length),
                withTemplate: "\"\""
            )
            let semAspasNS = semAspas as NSString
            guard atributoHidden.firstMatch(in: semAspas, options: [], range: NSRange(location: 0, length: semAspasNS.length)) != nil else {
                continue
            }

            let inicio = achado.range.location + achado.range.length
            let resto = NSRange(location: inicio, length: ns.length - inicio)
            let proximoScript = ns.range(of: "<script", options: .caseInsensitive, range: resto).location
            let fim = proximoScript == NSNotFound ? ns.length : proximoScript
            trechos.append(textoDe(ns.substring(with: NSRange(location: inicio, length: fim - inicio))))
        }
        return trechos
    }

    /// Texto puro de um trecho de HTML, com espaços simples.
    private static func textoDe(_ trecho: String) -> String {
        let semTags = trecho.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
        return semTags.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func resumir(_ texto: String, _ limite: Int) -> String {
        let limpo = texto.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return limpo.count > limite ? String(limpo.prefix(limite)) + "…" : limpo
    }

    private static func ocorrencias(_ termo: String, em texto: String) -> Int {
        texto.components(separatedBy: termo).count - 1
    }
}

// MARK: - Teste de janela

/// Seção TESTE DE JANELA: confere se a busca da janela de desenho nunca deixa de fora
/// um item visível. Não desenha nada de novo.
enum DiagnosticoJanela {
    // Mesmos valores usados em ContentView.
    private static let passo: CGFloat = 400
    private static let margem: CGFloat = 400
    private static let alcance: CGFloat = 1800
    /// Altura aproximada da área visível (tela menos as barras).
    private static let alturaVisivel: CGFloat = 600

    static func analisar(itens: [DrawItem]) -> String {
        var linhas: [String] = ["TESTE DE JANELA", "Itens desenhados: \(itens.count)"]
        guard !itens.isEmpty else {
            linhas.append("Nada para testar.")
            return linhas.joined(separator: "\n")
        }

        var ordenado = true
        for i in 1..<itens.count where CGFloat(itens[i].y) < CGFloat(itens[i - 1].y) {
            ordenado = false
            break
        }
        linhas.append(ordenado
            ? "Ordem por altura: crescente (ok)"
            : "Ordem por altura: FORA DE ORDEM (a busca da janela pode pular itens)")

        let alturaTotal = itens.reduce(CGFloat(0)) { maior, item in
            max(maior, CGFloat(item.y) + CGFloat(item.fontSize) + 80)
        }
        linhas.append("Altura total: \(Int(alturaTotal)) pt")

        var falhas = 0
        var primeira: String? = nil
        var offset: CGFloat = 0
        while offset <= alturaTotal {
            let faixa = CGFloat(Int(offset / passo))
            let renderizado = intervalo(itens, faixa * passo - margem, faixa * passo + alcance)
            let esperado = intervalo(itens, offset, offset + alturaVisivel)
            let faltando = esperado.filter { !renderizado.contains($0) }
            if !faltando.isEmpty {
                falhas += 1
                if primeira == nil {
                    let exemplo = String(itens[faltando[0]].text.prefix(40))
                    primeira = "Rolagem \(Int(offset)) pt: faltam \(faltando.count) de \(esperado.count) itens visíveis. Exemplo: \"\(exemplo)\" (y \(Int(itens[faltando[0]].y)))"
                }
            }
            offset += passo
        }

        linhas.append(falhas == 0
            ? "Resultado: nenhuma posição de rolagem perde itens visíveis (ok)."
            : "Resultado: FALHA em \(falhas) posições de rolagem.")
        if let primeira = primeira {
            linhas.append(primeira)
        }
        return linhas.joined(separator: "\n")
    }

    /// Mesma busca de ContentView.linhasVisiveis: índices dos itens com altura entre inicio e fim.
    private static func intervalo(_ itens: [DrawItem], _ inicio: CGFloat, _ fim: CGFloat) -> Range<Int> {
        var baixo = 0
        var alto = itens.count
        while baixo < alto {
            let meio = (baixo + alto) / 2
            if CGFloat(itens[meio].y) < inicio {
                baixo = meio + 1
            } else {
                alto = meio
            }
        }
        var fimIndice = baixo
        while fimIndice < itens.count && CGFloat(itens[fimIndice].y) <= fim {
            fimIndice += 1
        }
        return baixo..<fimIndice
    }
}

// MARK: - Página e relatório do motor

enum DiagnosticoPagina {
    struct Saida {
        let itens: [DrawItem]
        let tempoMontagem: Double
        let relatorio: String
        let tempoRelatorio: Double
    }

    /// Baixa a página. Devolve o HTML e o endereço final, depois de redirecionamentos.
    static func baixar(_ url: URL) async throws -> (html: String, base: URL) {
        let descarga = DownloadPagina { _ in }
        let (dados, resposta) = try await descarga.baixar(url)
        let html = String(decoding: dados, as: UTF8.self)
        return (html, resposta.url ?? url)
    }

    /// Monta a página e gera o relatório do motor ao mesmo tempo.
    static func montarERelatorio(html: String, largura: Float) async -> Saida {
        async let montagem: ([DrawItem], Double) = Task.detached(priority: .userInitiated) {
            cronometrar { Engine.render(html: html, width: largura) }
        }.value

        async let relatorio: (String, Double) = Task.detached(priority: .userInitiated) {
            cronometrar { relatorioDoMotor(html: html, largura: largura) }
        }.value

        let (itens, tempoMontagem) = await montagem
        let (texto, tempoRelatorio) = await relatorio
        return Saida(
            itens: itens,
            tempoMontagem: tempoMontagem,
            relatorio: texto,
            tempoRelatorio: tempoRelatorio
        )
    }
}

/// Texto do relatório do motor (DIAGNÓSTICO NUSKY até ÁRVORE).
private func relatorioDoMotor(html: String, largura: Float) -> String {
    let texto: String? = html.withCString { ptr in
        guard let saida = nusky_diagnose(ptr, largura, medirTextoDiagnostico) else { return nil }
        defer { nusky_free_string(saida) }
        return String(cString: saida)
    }
    return texto ?? "O motor não conseguiu gerar o relatório."
}

// MARK: - Modelo da tela

@MainActor
final class DiagnosticoModel: ObservableObject {
    @Published private(set) var atual: Etapa?
    @Published private(set) var concluidas: Set<Etapa> = []
    @Published private(set) var texto = ""
    @Published private(set) var erro: String?

    private var tarefa: Task<Void, Never>?
    private var tempos: [Etapa: Double] = [:]

    // Memória
    private var amostragem: Task<Void, Never>?
    private var usadaInicio: UInt64 = 0
    private var picoUsada: UInt64 = 0
    private var menorDisponivel: UInt64 = UInt64.max
    private var contagemAmostras = 0
    private var usadaAposEtapa: [Etapa: UInt64] = [:]

    /// Começa a análise. Não faz nada se ela já tiver começado.
    func iniciar(url: URL) {
        guard tarefa == nil else { return }
        tarefa = Task { await executar(url: url) }
    }

    /// Lê a memória a cada 50 ms, para achar o pico e a menor folga durante a análise.
    private func iniciarAmostragem() {
        amostragem = Task { [weak self] in
            while !Task.isCancelled {
                self?.amostrar()
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }

    private func pararAmostragem() {
        amostragem?.cancel()
        amostragem = nil
    }

    private func amostrar() {
        let usada = Memoria.usada()
        let disponivel = Memoria.disponivel()
        contagemAmostras += 1
        picoUsada = max(picoUsada, usada)
        if disponivel > 0 {
            menorDisponivel = min(menorDisponivel, disponivel)
        }
    }

    private func marcar(_ etapa: Etapa) {
        concluidas.insert(etapa)
        usadaAposEtapa[etapa] = Memoria.usada()
    }

    private func executar(url: URL) async {
        erro = nil
        texto = ""
        tempos = [:]
        concluidas = []
        usadaAposEtapa = [:]
        contagemAmostras = 0
        usadaInicio = Memoria.usada()
        picoUsada = usadaInicio
        menorDisponivel = UInt64.max

        iniciarAmostragem()
        defer { pararAmostragem() }

        let inicioTotal = CFAbsoluteTimeGetCurrent()
        let largura = Float(UIScreen.main.bounds.width)

        do {
            atual = .baixar
            let inicioBaixar = CFAbsoluteTimeGetCurrent()
            let (html, base) = try await DiagnosticoPagina.baixar(url)
            tempos[.baixar] = CFAbsoluteTimeGetCurrent() - inicioBaixar
            marcar(.baixar)

            atual = .folhas
            let inicioFolhas = CFAbsoluteTimeGetCurrent()
            let comFolhas = await FolhasExternas.incluir(em: html, base: base)
            tempos[.folhas] = CFAbsoluteTimeGetCurrent() - inicioFolhas
            marcar(.folhas)

            atual = .scripts
            let (scripts, tempoScripts) = cronometrar { DiagnosticoScripts.analisar(html: comFolhas) }
            let (dados, tempoDados) = cronometrar { DiagnosticoDados.analisar(html: comFolhas) }
            tempos[.scripts] = tempoScripts + tempoDados
            marcar(.scripts)

            atual = .montar
            let saida = await DiagnosticoPagina.montarERelatorio(html: comFolhas, largura: largura)
            tempos[.montar] = saida.tempoMontagem
            tempos[.relatorio] = saida.tempoRelatorio
            marcar(.montar)
            marcar(.relatorio)

            atual = .janela
            let (janela, tempoJanela) = cronometrar { DiagnosticoJanela.analisar(itens: saida.itens) }
            tempos[.janela] = tempoJanela
            marcar(.janela)

            // O JavaScript roda por último e fora da conta dos tempos acima,
            // para não mudar os números que já eram medidos antes.
            let js = await DiagnosticoJS.analisar(html: comFolhas, base: base, largura: largura)
                + "\n\n" + Desempenho.compartilhado.relatorio()

            let total = CFAbsoluteTimeGetCurrent() - inicioTotal
            texto = montarTexto(
                url: url,
                relatorio: saida.relatorio,
                scripts: scripts,
                dados: dados,
                janela: janela,
                js: js,
                total: total
            )
        } catch {
            erro = "Não consegui baixar a página: \(error.localizedDescription)"
        }
        atual = nil
    }

    private func montarTexto(url: URL, relatorio: String, scripts: String, dados: String, janela: String, js: String, total: Double) -> String {
        amostrar()
        let blocos = [
            "URL: \(url.absoluteString)",
            relatorio,
            scripts,
            dados,
            janela,
            js,
            montarTempos(total: total),
            montarMemoria()
        ]
        return blocos.joined(separator: "\n\n")
    }

    private func montarTempos(total: Double) -> String {
        var linhas = ["TEMPOS DO APP"]
        for etapa in Etapa.allCases {
            if let tempo = tempos[etapa] {
                linhas.append("\(etapa.linhaTempo): \(formatarSegundos(tempo))")
            }
        }
        linhas.append("Total: \(formatarSegundos(total))")
        return linhas.joined(separator: "\n")
    }

    private func montarMemoria() -> String {
        var linhas = ["MEMÓRIA DO APP"]
        linhas.append("Memória física do aparelho: \(Memoria.texto(Memoria.fisica))")
        linhas.append("Uso antes da análise: \(Memoria.texto(usadaInicio))")
        linhas.append("Pico durante a análise: \(Memoria.texto(picoUsada))")
        linhas.append("Uso no fim da análise: \(Memoria.texto(Memoria.usada()))")
        if menorDisponivel != UInt64.max {
            linhas.append("Menor disponível para o iOS: \(Memoria.texto(menorDisponivel))")
        } else {
            linhas.append("Menor disponível para o iOS: o iOS não informou")
        }
        linhas.append("Amostras: \(contagemAmostras), a cada 50 ms")
        linhas.append("Uso ao fim de cada etapa:")
        for etapa in Etapa.allCases {
            if let uso = usadaAposEtapa[etapa] {
                linhas.append("  \(etapa.linhaTempo): \(Memoria.texto(uso))")
            }
        }
        return linhas.joined(separator: "\n")
    }
}

// MARK: - JavaScript

/// Roda o JavaScript da página como o navegador faz e descreve o que sobrou na tela.
/// Mostra o que o relatório antigo não mostrava: o HTML DEPOIS dos scripts.
enum DiagnosticoJS {
    static func analisar(html: String, base: URL, largura: Float) async -> String {
        var linhas = ["JAVASCRIPT (depois dos scripts)"]

        guard JSRodador.ativo else {
            linhas.append("JavaScript desligado nos ajustes.")
            return linhas.joined(separator: "\n")
        }

        let inicio = CFAbsoluteTimeGetCurrent()
        let escuro = await MainActor.run { Aparencia.sitesEmModoEscuro() }
        let limiteJS = PerfisDeSite.para(host: base.host)?.tempoJS ?? JSRodador.limitePadrao
        // O Diagnóstico liga a captura de exceções e a busca de código (ver JSRodador.capturarExcecoes); desliga ao sair.
        JSRodador.capturarExcecoes = true
        defer { JSRodador.capturarExcecoes = false }
        let rodado = await JSRodador.processar(html: html, pagina: base, largura: Int(largura), escuro: escuro, limite: limiteJS)
        let tempoTotal = CFAbsoluteTimeGetCurrent() - inicio

        // Alguns sites (claude.ai) só montam a tela depois da primeira exibição, no modo vivo. O diagnóstico espera
        // um pouco (no mínimo 8 s e até 20 s, parando quando passam 3 s sem mudança) e usa o último HTML que o app montou:
        // é a página que o usuário vê. Com 2,5 s o relatório fechava antes de o app terminar de montar (claude.ai, ChatGPT).
        let vivo = HTMLVivo()
        var esperaViva = 0.0
        if let sessao = rodado.sessao {
            sessao.ligar { vivo.guardar($0) }
            var vistos = vivo.atualizacoes
            var ultimaMudanca = 0.0
            while esperaViva < 20 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                esperaViva += 0.5
                if vivo.atualizacoes != vistos {
                    vistos = vivo.atualizacoes
                    ultimaMudanca = esperaViva
                }
                if vistos > 0 && esperaViva >= 8 && esperaViva - ultimaMudanca >= 3 { break }
            }
        }
        // Antes de fechar, pergunta o que ficou esperando: é a pista quando nada erra e a tela não monta.
        var pendencias = ""
        var trechos = ""
        if let sessao = rodado.sessao {
            pendencias = await sessao.pendencias()
            trechos = await sessao.buscarNoCodigo(["software is out of date", "data-chunk-error", "__reactRouterContext", "hydrateRoot"])
        }
        // O diagnóstico só olha o resultado: a sessão viva não pode ficar aberta (memória).
        rodado.sessao?.fechar()

        guard let r = rodado.relatorio else {
            linhas.append("O JavaScript não rodou (sem script ou o motor não leu a árvore).")
            return linhas.joined(separator: "\n")
        }

        linhas.append("Tema entregue aos sites (prefers-color-scheme): \(escuro ? "escuro" : "claro")")
        linhas.append("Scripts executados: \(r.executados)")
        linhas.append("Scripts ignorados: \(r.ignorados)")
        linhas.append("Pedidos de rede: \(r.requisicoes)")
        linhas.append("Rastreadores bloqueados: \(r.bloqueados)")
        linhas.append("JavaScript continuou vivo depois da primeira exibição: \(r.sessaoViva ? "sim" : "não")")
        linhas.append("Tempo do JavaScript: \(formatarSegundos(r.tempo)) (medido de fora: \(formatarSegundos(tempoTotal)))")
        linhas.append("Estourou o limite de tempo: \(r.estourouLimite ? "SIM" : "não")")
        linhas.append("HTML final veio do JavaScript: \(r.usouResultado ? "sim" : "NÃO (usou o HTML original)")")
        linhas.append("Erros: \(r.erros.count)")
        for erro in r.erros.prefix(25) {
            linhas.append("  - " + String(erro.prefix(600)))
        }
        if r.erros.count > 25 {
            linhas.append("  … e mais \(r.erros.count - 25)")
        }

        let final = vivo.ultimo ?? rodado.html
        if rodado.sessao != nil {
            linhas.append("Espera no modo vivo: \(String(format: "%.1f", esperaViva)) s, \(vivo.atualizacoes) atualizações do HTML (o HTML final abaixo é o último recebido)")
            if !pendencias.isEmpty {
                linhas.append("PENDÊNCIAS no fim da espera:")
                for l in pendencias.split(separator: "\n", omittingEmptySubsequences: true) { linhas.append("  " + l) }
            }
            linhas.append("TRECHOS DO HTML (código de boot que vem dentro da página):")
            for l in trechosDoHTML(html, termos: ["import(\"", "__reactRouterRouteModules", "Hydratio"], max: 2, antes: 160, depois: 520) { linhas.append("  " + l) }
            if !trechos.isEmpty {
                linhas.append("TRECHOS DE CÓDIGO (busca nos scripts baixados):")
                for l in trechos.split(separator: "\n", omittingEmptySubsequences: true) { linhas.append("  " + l) }
            }
        }
        linhas.append("")
        linhas.append("HTML FINAL: \(final.utf8.count) bytes (antes: \(html.utf8.count) bytes)")
        linhas.append("Tag <html> final: " + trecho(de: final, padrao: "<html[^>]*>", limite: 300))
        linhas.append("Tag <body> final: " + trecho(de: final, padrao: "<body[^>]*>", limite: 300))

        // Desenha o HTML final com o mesmo motor e mede o que apareceu.
        let itens = await Task.detached(priority: .userInitiated) {
            Engine.render(html: final, width: largura)
        }.value
        let letras = itens.reduce(0) { $0 + $1.text.count }
        let altura = (itens.map { $0.y + $0.fontSize }.max() ?? 0)
        linhas.append("Itens desenhados no HTML final: \(itens.count)")
        linhas.append("Caracteres desenhados no HTML final: \(letras)")
        linhas.append("Altura do conteúdo final: \(Int(altura)) pt")
        if itens.isEmpty {
            linhas.append("ATENÇÃO: nada foi desenhado. É isso que deixa a tela preta ou vazia.")
        } else {
            linhas.append("Primeiros textos desenhados:")
            for item in itens.prefix(12) {
                let cor = item.cor.map { String(format: "cor %.2f,%.2f,%.2f", $0.r, $0.g, $0.b) } ?? "sem cor"
                linhas.append("  y=\(Int(item.y)) \(cor): " + String(item.text.prefix(80)))
            }
        }

        // Quais elementos o JavaScript deixou na página (diz se o app montou a tela, mesmo que nada tenha sido desenhado).
        linhas.append("")
        linhas.append(contagemDeElementos(final))

        // O começo do corpo mostra se o React trocou a página por outra coisa.
        linhas.append("")
        linhas.append("Início do <body> final (sem scripts, estilos e imagens embutidas, 1200 caracteres):")
        linhas.append(inicioDoCorpo(final, limite: 1200))

        return linhas.joined(separator: "\n")
    }

    /// Trechos do HTML da página ao redor de cada termo (o código de boot que vem dentro do próprio HTML, por exemplo o `import(...)`
    /// que carrega o arquivo de entrada do app). Até `max` ocorrências por termo; quebras de linha viram espaço.
    private static func trechosDoHTML(_ html: String, termos: [String], max: Int, antes: Int, depois: Int) -> [String] {
        let ns = html as NSString
        var saida: [String] = []
        for termo in termos {
            var achados = 0
            var busca = NSRange(location: 0, length: ns.length)
            while achados < max {
                let r = ns.range(of: termo, options: [], range: busca)
                if r.location == NSNotFound { break }
                let ini = Swift.max(0, r.location - antes)
                let fim = Swift.min(ns.length, r.location + r.length + depois)
                let texto = ns.substring(with: NSRange(location: ini, length: fim - ini))
                    .replacingOccurrences(of: "\n", with: " ")
                saida.append("\"\(termo)\" no HTML (posição \(r.location) de \(ns.length)):")
                saida.append("  " + texto)
                achados += 1
                let proximo = r.location + r.length
                busca = NSRange(location: proximo, length: ns.length - proximo)
            }
            if achados == 0 { saida.append("\"\(termo)\": não há no HTML") }
        }
        return saida
    }

    private static func trecho(de texto: String, padrao: String, limite: Int) -> String {
        guard let regex = try? NSRegularExpression(pattern: padrao, options: [.caseInsensitive]) else { return "-" }
        let ns = texto as NSString
        guard let m = regex.firstMatch(in: texto, range: NSRange(location: 0, length: ns.length)) else {
            return "não achei"
        }
        return String(ns.substring(with: m.range).prefix(limite))
    }

    private static func inicioDoCorpo(_ html: String, limite: Int) -> String {
        guard let achado = html.range(of: "<body", options: .caseInsensitive) else { return "(sem <body>)" }
        var corpo = String(html[achado.lowerBound...])
        for padrao in ["<script\\b[\\s\\S]*?</script>", "<style\\b[\\s\\S]*?</style>", "<link\\b[^>]*>", "data:[^\"')\\s]{40,}"] {
            corpo = corpo.replacingOccurrences(of: padrao, with: padrao.hasPrefix("data:") ? "data:…" : "", options: [.regularExpression, .caseInsensitive])
        }
        return String(corpo.prefix(limite))
    }

    /// Total de elementos do HTML final, as tags mais comuns e os elementos personalizados (tag com hífen).
    private static func contagemDeElementos(_ htmlCompleto: String) -> String {
        // O texto de <script> e <style> tem "<length>", "<color>" e coisas assim (CSS @property): não são elementos.
        var html = htmlCompleto
        for padrao in ["<script\\b[\\s\\S]*?</script>", "<style\\b[\\s\\S]*?</style>"] {
            html = html.replacingOccurrences(of: padrao, with: "", options: [.regularExpression, .caseInsensitive])
        }
        guard let regex = try? NSRegularExpression(pattern: "<([a-zA-Z][a-zA-Z0-9-]*)", options: []) else { return "Elementos no HTML final: -" }
        let ns = html as NSString
        var contagem: [String: Int] = [:]
        var total = 0
        regex.enumerateMatches(in: html, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            guard let m = m, m.numberOfRanges > 1 else { return }
            let nome = ns.substring(with: m.range(at: 1)).lowercased()
            if nome == "script" || nome == "style" || nome == "link" || nome == "meta" || nome == "path" { return }
            contagem[nome, default: 0] += 1
            total += 1
        }
        let comuns = contagem.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(10).map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        let personalizados = contagem.filter { $0.key.contains("-") }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(15).map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        return "Elementos no HTML final: \(total) (sem script, style, link, meta e path)\n"
            + "  mais comuns: \(comuns.isEmpty ? "nenhum" : comuns)\n"
            + "  personalizados (com hífen): \(personalizados.isEmpty ? "nenhum" : personalizados)"
    }
}

// MARK: - Telas

/// Um passo da análise: símbolo em um quadrado. Verde quando concluído; pulsa quando é o atual.
struct PassoEtapa: View {
    let etapa: Etapa
    let atual: Bool
    let concluida: Bool
    @State private var pulsando = false

    var body: some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 10)
                .fill(concluida ? Color.green.opacity(0.18) : Color(UIColor.tertiarySystemFill))
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: etapa.simbolo)
                        .font(.system(size: 18))
                        .foregroundColor(concluida ? .green : .primary)
                        .scaleEffect(pulsando ? 1.2 : 1.0)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(concluida ? Color.green : Color.clear, lineWidth: 2)
                )
            Text(etapa.rotulo)
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .onChange(of: atual) { ativo in
            if ativo {
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
                    pulsando = true
                }
            } else {
                withAnimation(.default) {
                    pulsando = false
                }
            }
        }
    }
}

/// Linha com as seis etapas e a frase da etapa atual.
struct PainelEtapas: View {
    let atual: Etapa?
    let concluidas: Set<Etapa>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 4) {
                ForEach(Etapa.allCases, id: \.self) { etapa in
                    PassoEtapa(
                        etapa: etapa,
                        atual: atual == etapa,
                        concluida: concluidas.contains(etapa)
                    )
                }
            }
            if let atual = atual {
                Text(atual.titulo)
                    .font(.subheadline)
            } else if concluidas.count == Etapa.allCases.count {
                Text("Análise concluída")
                    .font(.subheadline)
            }
        }
    }
}

/// Texto do relatório em UITextView, rolável e selecionável.
struct RelatorioTexto: UIViewRepresentable {
    let texto: String
    let escuro: Bool

    func makeUIView(context: Context) -> UITextView {
        let visao = UITextView()
        visao.isEditable = false
        visao.isSelectable = true
        visao.font = UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        visao.backgroundColor = .clear
        visao.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        return visao
    }

    func updateUIView(_ visao: UITextView, context: Context) {
        visao.textColor = escuro ? UIColor.white : UIColor.black
        if visao.text != texto {
            visao.text = texto
        }
    }
}

/// Relatório de diagnóstico da página aberta. Vai dentro de um `PainelVidro`.
struct DiagnosticoView: View {
    /// Nil quando nenhuma página está aberta (por exemplo, a tela inicial).
    let url: URL?
    @StateObject private var modelo = DiagnosticoModel()
    @State private var copiado = false
    @Environment(\.colorScheme) private var esquema

    init(url: URL?) {
        self.url = url
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                PainelEtapas(atual: modelo.atual, concluidas: modelo.concluidas)
                Text("Quadrado verde: etapa concluída. Símbolo pulsando: etapa em andamento.")
                    .font(.system(size: 12))
                    .opacity(0.6)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.09)))

            if url == nil {
                Text("Nenhuma página aberta. Abra um site e volte para cá.")
                    .font(.system(size: 15))
                    .opacity(0.7)
            }

            if let erro = modelo.erro {
                Text(erro)
                    .font(.system(size: 15))
                    .foregroundColor(.red)
            }

            RelatorioTexto(texto: modelo.texto, escuro: esquema == .dark)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.09)))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Button {
                UIPasteboard.general.string = modelo.texto
                copiado = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: copiado ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 15, weight: .semibold))
                    Text(copiado ? "Relatório copiado" : "Copiar relatório")
                        .font(.system(size: 16, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .contentShape(Capsule())
            }
            .buttonStyle(EstiloToque(forma: .capsula))
            .disabled(modelo.texto.isEmpty)
            .opacity(modelo.texto.isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
        .onAppear {
            if let url {
                modelo.iniciar(url: url)
            }
        }
    }
}

/// Guarda o último HTML que a sessão viva entregou, para o diagnóstico ler de outra fila.
private final class HTMLVivo: @unchecked Sendable {
    private let trava = NSLock()
    private var texto: String?
    private var total = 0

    func guardar(_ novo: String) {
        trava.lock()
        texto = novo
        total += 1
        trava.unlock()
    }

    var ultimo: String? {
        trava.lock()
        defer { trava.unlock() }
        return texto
    }

    var atualizacoes: Int {
        trava.lock()
        defer { trava.unlock() }
        return total
    }
}
