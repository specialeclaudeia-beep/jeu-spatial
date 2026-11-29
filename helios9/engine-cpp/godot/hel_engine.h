/* hel_engine.h — ABI C publique du moteur HEL-Lang (GDExtension / navigateur / WASM).
   Stable : hel_engine_run_ex inchangée ; tout complément est ADDITIF (ex. ex2, phase 2). */
#ifndef HEL_ENGINE_H
#define HEL_ENGINE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Version du moteur, ex. "hel-engine 0.12.0-cpp". Chaîne statique — ne pas libérer. */
const char* hel_engine_version(void);

/* Vérifie puis (si aucune erreur) simule un programme. Retourne un JSON :
   {"ok":bool,"outputs":int,
    "lines":[{"type","text"}...],
    "events":[{"type","line","ticks"[,"detail"][,"data":{...}]}...],
    "log":[{"tick","text"}...],
    "errors":[{"line","message"}...],"warnings":[{"line","message"}...]}
   Depuis 0.11 (29/11/2026) : un programme qui a une erreur ne tourne pas (ok = false,
   une ligne « Error at line N: … » par erreur, aucune autre ligne exécutée).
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

/* Vérifie un programme sans l'exécuter (0.11). deviceSpec : appareils déclarés par le jeu,
   "engine 2;thruster left" (un « =watts » après le nom est accepté et ignoré).
   Retourne {"ok":bool,"errors":[{"line","message"}...],"warnings":[...]} — à libérer avec hel_engine_free(). */
const char* hel_engine_check(const char* source, const char* deviceSpec);

/* La table des commandes du langage (0.11), pour l'éditeur : coloration et aide.
   {"commands":[{"id","family","familyLabel","words":[...],"syntax","help","example","block","error"}...],
    "sensors":[{"name","unit","note"}...],"machines":[...],"keywords":[...],"constants":[...],"comparators":[...]}
   À libérer avec hel_engine_free(). */
const char* hel_engine_commands(void);

/* Le TEST avec une durée choisie (0.12, étape C) — SUR-ENSEMBLE de ex2 :
   - maxTicks : durée du TEST en ticks (60 ticks = 1 seconde de jeu) ; ≤ 0 → 600 (10 s).
   Depuis 0.12, le TEST tourne PAS À PAS avec le même moteur que les ordinateurs du jeu :
   always repeat tourne pendant toute la durée, wait attend vraiment. La sortie ajoute
   "ticks" (ticks joués), "testLimit" (vrai si le programme tournait encore à la fin),
   et le tick de chaque ligne ("tick") et de chaque événement ("tick"). */
const char* hel_engine_run_ex3(const char* source,
                               unsigned int seed,
                               const char* localIp,
                               const char* fakeInbox,
                               double joystickX,
                               double joystickY,
                               double defaultNominalPower,
                               const char* nominalSpec,
                               int maxTicks);

void hel_engine_free(const char* s);

/* ═══ Chef d'orchestre (0.12, étape C) ═══════════════════════════════════════
   Les ordinateurs du jeu tournent EN CONTINU. Le jeu :
     1. crée un chef d'orchestre (hel_orch_new) puis un ordinateur par programme (hel_orch_create) ;
     2. le lance (hel_orch_start : refusé si le programme a une erreur, voir sa sortie) ;
     3. à chaque tick (60 par seconde de jeu) : donne ses entrées (hel_orch_update_inputs),
        appelle hel_orch_tick, puis lit ce qui s'est passé (hel_orch_output).
   Mode réel (testMode = 0) : les sondes, le joystick, les touches et les nominales viennent du
   jeu ; une sonde ou une nominale absente donne une erreur (rien n'est inventé).
   Mode TEST (testMode = 1) : sondes, touches et confirmations simulées, durée bornée.
   Les numéros (chef d'orchestre, ordinateur) sont toujours > 0 ; 0 = échec.
   Un seul fil (celui du jeu) : ne pas appeler ces fonctions depuis plusieurs fils à la fois. */
int  hel_orch_new(void);
void hel_orch_free(int orch);
/* testTicks : TEST seulement, durée en ticks (0 → 600, < 0 → sans limite).
   nominalSpec : appareils du jeu et leurs nominales, "engine 2=4000;thruster left=1500". */
int  hel_orch_create(int orch, const char* source, const char* name, const char* localIp,
                     int testMode, int testTicks, unsigned int seed,
                     double defaultNominalPower, const char* nominalSpec);
int  hel_orch_start(int orch, int id);      /* 1 = lancé (ou relancé depuis le début) */
/* id = 0 : pour tous les ordinateurs. sensorSpec : "temp=650;pressure=1.2". keysDown : "c;a". */
int  hel_orch_update_inputs(int orch, int id, double joystickX, double joystickY,
                            const char* sensorSpec, const char* keysDown);
/* Dépose un message (type : message, alert ou approb) dans la boîte de réception. */
int  hel_orch_deliver(int orch, int id, const char* type, const char* from, const char* text);
void hel_orch_tick(int orch, int count);    /* count ticks (au moins 1) pour tous les ordinateurs en marche */
int  hel_orch_pause(int orch, int id);
int  hel_orch_resume(int orch, int id);
int  hel_orch_stop(int orch, int id);       /* plus rien ne tourne ni ne sort ensuite */
int  hel_orch_destroy(int orch, int id);
/* Ce que l'ordinateur a écrit et fait depuis le dernier appel (puis c'est vidé) :
   {"id","status","ticks","lines":[{"type","text","tick"}...],"events":[{"type","line","ticks","tick"[,"detail"][,"data"]}...]}
   status : "créé", "en marche", "en pause", "fini", "en erreur", "arrêté", "refusé" (ou "inconnu").
   À libérer avec hel_engine_free(). */
const char* hel_orch_output(int orch, int id);
/* {"id","exists","name","status","test","ticks","steps","testLimit","errors":[...],"warnings":[...]} — à libérer avec hel_engine_free(). */
const char* hel_orch_status(int orch, int id);

#ifdef __cplusplus
} /* extern "C" */
#endif
#endif /* HEL_ENGINE_H */
