/* hel_engine.h — ABI C publique du moteur HEL-Lang (GDExtension / navigateur / WASM).
   Stable : hel_engine_run_ex inchangée ; tout complément est ADDITIF (ex. ex2, phase 2). */
#ifndef HEL_ENGINE_H
#define HEL_ENGINE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Version du moteur, ex. "hel-engine 0.9.0-cpp". Chaîne statique — ne pas libérer. */
const char* hel_engine_version(void);

/* Parse + simule un programme. Retourne un JSON :
   {"ok":bool,"outputs":int,
    "lines":[{"type","text"}...],
    "events":[{"type","line","ticks"[,"detail"][,"data":{...}]}...],
    "log":[{"tick","text"}...]}
   La chaîne retournée appartient au moteur : la libérer avec hel_engine_free(). */
const char* hel_engine_run(const char* source);

/* Variante complète :
   - seed      : graine PRNG 32 bits (0 → 42), élargie en 64 bits en interne (fmix)
   - localIp   : adresse locale affichée ("" → 166.016.900)
   - fakeInbox : messages pré-chargés ; entrées séparées par '\n',
                 champs séparés par U+001F : "alert\x1f166.016.016\x1fTEST ALERTE" */
const char* hel_engine_run_ex(const char* source,
                              unsigned int seed,
                              const char* localIp,
                              const char* fakeInbox);

/* Variante complète « manette + nominal » (phase 2) — SUR-ENSEMBLE de ex :
   - joystickX / joystickY  : axes −1000…1000 (bornés, NaN → 0)
   - defaultNominalPower    : repli si aucun nominal explicite (≤ 0 ou non fini → 2000)
   - nominalSpec            : "moteur=4000;cooler=1500;*=3000" — aucune table définitive côté moteur
   La chaîne retournée appartient au moteur : la libérer avec hel_engine_free(). */
const char* hel_engine_run_ex2(const char* source,
                               unsigned int seed,
                               const char* localIp,
                               const char* fakeInbox,
                               double joystickX,
                               double joystickY,
                               double defaultNominalPower,
                               const char* nominalSpec);

void hel_engine_free(const char* s);

#ifdef __cplusplus
} /* extern "C" */
#endif
#endif /* HEL_ENGINE_H */
