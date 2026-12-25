import Foundation

/// La pagina per guardare un video di YouTube con il SUO lettore ufficiale (IFrame Player API).
/// Perche' questo e non la pagina youtube.com: il lettore dice da solo se sta andando, a che secondo e' e perche' non parte, senza toccare
/// ne' leggere la pagina di YouTube; e' il modo previsto per le app. Se il proprietario non permette il video fuori da YouTube si passa
/// alla pagina vera, e play lo tocca l'utente. Niente si scarica, niente copre il lettore, la pubblicita' va come vuole YouTube.
enum LettoreYouTube {
    /// L'app si presenta con il suo nome, come chiede YouTube a chi incorpora il lettore: senza, il lettore da' l'errore 153.
    static func origine(_ bundle: String?) -> String {
        let b = (bundle ?? "").lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }
        return "https://" + (b.isEmpty ? "canaliai.app" : b)
    }
    /// Sotto al lettore resta libero: li' stanno la freccia e l'avviso di chi guida. Sopra al lettore non si mette niente.
    static let striscia = 48.0
    static let api = "https://www.youtube.com/iframe_api"

    static func pagina(_ id: String, origine: String, api: String = LettoreYouTube.api) -> String? {
        guard id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil else { return nil }
        return """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <meta name="referrer" content="strict-origin-when-cross-origin"><title>Lettore di YouTube</title>
        <style>html,body{margin:0;background:#000;height:100%}#l{position:absolute;left:0;top:0;width:100%;height:calc(100% - \(Int(striscia))px);min-width:200px;min-height:200px;border:0;display:block}</style></head>
        <body><div id="l"></div><script>
        (function(){
          var s={pronto:false,stato:-1,t:0,durata:0,errore:0,fermo:false,muto:true},p=null;
          window.__lettore={
            leggi:function(){try{if(p&&s.pronto){s.stato=p.getPlayerState();s.t=p.getCurrentTime()||0;s.durata=p.getDuration()||0;s.muto=p.isMuted()}}catch(e){}return JSON.stringify(s)},
            vai:function(){try{if(p&&s.pronto){p.playVideo()}}catch(e){}return 'ok'},
            pausa:function(){try{if(p&&s.pronto){p.pauseVideo()}}catch(e){}return 'ok'},
            a:function(t){try{if(p&&s.pronto){p.seekTo(t,true);p.playVideo()}}catch(e){}return 'ok'}
          };
          window.onYouTubeIframeAPIReady=function(){
            p=new YT.Player('l',{width:'100%',height:'100%',videoId:'\(id)',playerVars:{autoplay:1,mute:1,playsinline:1,controls:1,rel:0,origin:'\(origine)'},
              events:{onReady:function(){s.pronto=true;p.mute();p.playVideo()},
                      onStateChange:function(e){s.stato=e.data;if(e.data===1){s.fermo=false}},
                      onError:function(e){s.errore=e.data||-1},
                      onAutoplayBlocked:function(){s.fermo=true}}});
          };
          var j=document.createElement('script');j.src='\(api)';j.onerror=function(){s.errore=-2};document.head.appendChild(j);
        })();
        </script></body></html>
        """
    }

    struct Stato: Decodable, Equatable {
        var pronto = false, stato = -1, t = 0.0, durata = 0.0, errore = 0, fermo = false, muto = true
        /// 1 = va. Durante la pubblicita' il tempo del video non avanza: si aspetta, senza guardarla e senza saltarla.
        var va: Bool { stato == 1 }
        var finito: Bool { stato == 0 }
    }
    static func leggi(_ s: String?) -> Stato? { s.flatMap { try? JSONDecoder().decode(Stato.self, from: Data($0.utf8)) } }

    /// Perche' non parte. nil = l'errore si puo' provare a superare con la pagina normale.
    static func fuoriDaYouTube(_ errore: Int) -> Bool { [101, 150, 153, 5].contains(errore) }
    static func spiega(_ errore: Int) -> String {
        switch errore {
        case 100: "YouTube dice che il video non c'e' piu' o e' privato."
        case 101, 150: "Il proprietario non lo fa vedere fuori da YouTube."
        case 153: "YouTube non ha riconosciuto l'app e non lo fa partire qui."
        case 2: "Il link non e' giusto."
        case -2: "Il lettore di YouTube non si carica: controlla la connessione."
        default: "Il lettore di YouTube non riesce a mostrarlo."
        }
    }

    /// Appena partito il lettore dice spesso durata 0: si aspetta un po', poi si comincia lo stesso.
    static func conDurata(_ s0: Stato, entro: Double = 5, passo: Double = 0.3, _ leggi: () async -> Stato?) async -> Stato {
        var s = s0
        let fine = Date().addingTimeInterval(entro)
        while !Task.isCancelled, s.errore == 0, s.durata <= 0, Date() < fine { try? await Task.sleep(nanoseconds: UInt64(passo * 1e9)); s = await leggi() ?? s }
        return s
    }
    /// Saputa la durata dopo aver gia' guardato i primi 200 secondi: cosa resta.
    static func restano(_ durata: Double) -> [ClosedRange<Double>] { durata > 200 ? tratti(durata).filter { $0.lowerBound >= 200 } : [] }

    /// Cosa guardare: tutto fino a 3 minuti; se e' lungo l'inizio, qualche pezzo in mezzo e la fine (coi comandi del lettore, come farebbe un dito).
    static func tratti(_ durata: Double) -> [ClosedRange<Double>] {
        guard durata > 0 else { return [0...200] }        // non si sa ancora quanto dura: i primi 3 minuti
        guard durata > 200 else { return [0...max(1, durata)] }
        let n = durata > 1200 ? 6 : 4, lungo = 14.0
        let mezzo = (1...n).map { i -> ClosedRange<Double> in let c = 45 + (durata - 45 - 25) * Double(i) / Double(n + 1); return c...(c + lungo) }
        return [0...45] + mezzo + [(durata - 25)...durata]
    }
}
