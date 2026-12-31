import Link from "next/link";
import { redirect } from "next/navigation";
import { signOut } from "../../actions";
import { resolvePalmaPrincipal } from "../../../lib/platform/server/principal";

export const dynamic = "force-dynamic";

const samples = [
  { label: "Amharic — stock receipt", text: "ዛሬ ከአቅራቢው ሃምሳ ካርቶን ዘይት ተቀብለናል።" },
  { label: "Amharic — quantity and exception", text: "ሶስት ካርቶኖች ተበላሽተዋል፤ እባክዎ በደረሰኙ ላይ ይመዝግቡ።" },
  { label: "English — supplier quotation", text: "The supplier quoted 1,250 birr per carton, minimum order quantity 40 cartons, delivery in five days." },
  { label: "Amharic-English — code switching", text: "የsugar አሁን stock 18 bags ብቻ ነው።" },
  { label: "Amharic — negation", text: "ይህ ዋጋ የtransport ወጪን አያካትትም።" },
];

export default async function PalmaSpeechLabPage() {
  const resolution = await resolvePalmaPrincipal();
  if (resolution.status === "unauthenticated") redirect("/login");
  if (resolution.status !== "authorized") {
    return <main className="workspace-shell"><section className="workspace-card">
      <p className="eyebrow">PALMA OS / ACCESS CONTROL</p>
      <h1>Company membership required.</h1>
      <p>An active company membership is required to access the speech evaluation workspace.</p>
      <form action={signOut}><button className="quiet-button">Sign out</button></form>
    </section></main>;
  }

  return <main className="module-shell">
    <div className="module-header">
      <Link className="module-brand" href="/os"><img src="/brand/palma-wordmark.svg" alt="Palma" /> <span>LOCAL SPEECH LAB</span></Link>
      <div className="module-header-actions">
        <Link className="module-secondary" href="/os">Back to PALMA OS</Link>
        <form action={signOut}><button className="module-secondary">Sign out</button></form>
      </div>
    </div>
    <section className="module-hero">
      <p className="eyebrow">PALMA / EXPERIMENTAL TOOLING</p>
      <h1>Local speech recognition.<br />Measured before integration.</h1>
      <p>Evaluate TinyASR in its upstream browser demo using non-sensitive sample phrases. The demo runs inference in your browser after downloading the selected model. Audio should remain on your device; do not use customer, patient, employee or supplier recordings in this experiment.</p>
      <p><a className="os-module-link" href="https://dkaraush.github.io/tinyasr/web/" target="_blank" rel="noopener noreferrer">Open official TinyASR browser demo ↗</a></p>
    </section>
    <section className="module-section">
      <div className="module-section-head"><div><p className="eyebrow">TEST PROCEDURE</p><h2>Run a controlled first-pass test</h2><p>Use a quiet environment first. Select Amharic, English or the matching model pack, then record yourself reading each phrase or use a locally generated audio file. Repeat once in realistic background noise.</p></div></div>
      <div className="os-capability-grid">
        {samples.map((sample, index) => <article className="os-capability-card" key={sample.label}>
          <div className="os-module-card-head"><span className="os-status os-status--planned">Synthetic test phrase</span><span className="os-module-code">TEST {index + 1}</span></div>
          <h3>{sample.label}</h3>
          <p lang={sample.label.startsWith("Amharic") ? "am" : "en"}>{sample.text}</p>
        </article>)}
      </div>
    </section>
    <section className="module-section">
      <div className="module-section-head"><div><p className="eyebrow">ACCEPTANCE EVIDENCE</p><h2>Record what actually happened</h2><p>Do not treat a successful transcription as proof of accuracy. Compare the output against the phrase you read, especially amounts, quantities, negation and product names.</p></div></div>
      <div className="os-principles">
        <p><b>Language coverage.</b> Record whether the selected Amharic and English packs load and transcribe successfully. Score mixed-language speech separately.</p>
        <p><b>Accuracy.</b> Count wrong, missing and inserted words. Mark every changed number, unit, date or negation as a critical error.</p>
        <p><b>Latency.</b> Record audio duration and elapsed processing time on the device. Note device temperature, memory pressure and browser crashes.</p>
        <p><b>Offline behaviour.</b> After model download, disable network access and repeat a test. A valid local run must still transcribe; model downloads themselves require connectivity initially.</p>
        <p><b>Privacy.</b> Do not upload sensitive recordings. The Palma page does not capture, receive, store or transmit audio or transcripts.</p>
        <p><b>Decision boundary.</b> No transcript from this experiment is a supplier quote, stock movement, purchase request, medical record or accounting entry.</p>
      </div>
    </section>
    <section className="module-section">
      <div className="os-capability-card">
        <p className="eyebrow">AUTOMATED METRICS</p>
        <h2>WER / CER evaluator</h2>
        <p>For a controlled dataset, run the local evaluator against paired human reference and model hypothesis transcripts. It reports corpus-level word error rate and character error rate by language.</p>
        <pre><code>{'npm run test:tinyasr\nnode scripts/tinyasr-eval.mjs ./private-evaluation.jsonl'}</code></pre>
        <p>Keep real recordings and identifiable transcripts outside Git. The JSONL input is processed locally by the script and is not uploaded.</p>
        <Link className="os-module-link" href="https://github.com/yarednegatuassefa-coder/palma-trade-os/blob/feat/tinyasr-local-speech-evaluation/docs/tinyasr-adoption.md" target="_blank">Read the full evaluation protocol ↗</Link>
      </div>
    </section>
    <footer className="fieldwork-footer"><span>PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C.</span><span>EXPERIMENTAL · NOT A PRODUCTION FEATURE</span></footer>
  </main>;
}
