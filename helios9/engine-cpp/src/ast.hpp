/* ═══════════════════════════════════════════════════════════
   ast.hpp — nœuds HEL-Lang (port structuré du parseur JS).
   Un seul struct Stmt, volontairement simple : la page
   Notion prime sur l'élégance orientée objet ; cette forme
   reflète 1:1 le moteur JS validé et reste triviale à porter
   vers un variant<> discriminé si le besoin apparaît.
   ═══════════════════════════════════════════════════════════ */
#pragma once
#include <string>
#include <vector>
#include <memory>
#include "value.hpp"

namespace hel {

/* Sorte d'instruction. Depuis l'étape B (29/11/2026), chaque sorte est décrite UNE fois dans la
   table des commandes (commands.cpp) : forme, vérifications, action, aide.
   - Bad    : ligne qui commence par un mot de commande mais mal écrite ; le message d'erreur
              exact est dans Stmt::badMessage (jamais sautée en silence).
   - Effect : commande dont tout (forme, vérification, action) est dans sa ligne de la table ;
              c'est la sorte à utiliser pour AJOUTER une commande simple.
   - Unknown : ligne qu'aucune entrée de la table ne reconnaît. */
enum class Kind {
    Always, Repeat, While,
    If, ElseIf, Else, Then, CreateCommand,
    Check,
    Ask, Start, Stop, Put, Sup,
    Send, Receive, ReceiveOnly, Respond, Reply,
    Wait, Unwait,
    Break, Continue, Pause, Resume, Return,
    Assign, Call, Power, Approb, Confirm,
    Log, Show, ShowLog, ClearLog, ClearScreen,
    Effect, Bad,
    Unknown
};

struct CommandDef;   // une ligne de la table des commandes (commands.hpp)
struct Stmt;
using StmtPtr = std::unique_ptr<Stmt>;

struct Stmt {
    Kind kind = Kind::Unknown;
    int line = 0;
    int indent = 0;
    int loopPos = 0;            // n-ième wait de la boucle (spec §6), 0 = non défini
    std::string text;           // texte source (debug / analyseurs)

    std::string condSrc;        // if / else if / while / log / show / wait cond
    std::string name;           // ask / sup / assign / call / create command
    std::string machine;        // start / stop / put / …
    std::string exprSrc;        // expression générique
    std::string left, right;    // check
    std::string key;            // while "c" pressed
    std::string from;           // receive only wtd … from
    std::string type;           // send type ('message'|'alert')
    std::string action;         // approb action
    std::string target;         // send/reply/approb target ('network' ou ip)
    std::vector<std::string> types;    // receive only wtd (…)
    std::vector<std::string> argsSrc;  // call args
    std::string paramsText;            // create command params (splitArgs)
    std::vector<std::string> params;   // create command params (validés)

    int n = 0;                  // repeat n
    int freq = 0;               // always repeat frequency(n) (0 = absent)
    int freqTicks = 0;          // send … frequency(n)
    int ticks = -1;             // confirm(n) ; -1 = sans argument
    int index = 0;              // unwait "n" ; 0 = unwait seul (annule l'attente en cours)
    double durTicks = -1;       // wait (120) ; <0 = absent
    std::string suffix;         // wait(…)+ / wait(…)-
    std::string axis;           // x% / y% power — 'x' | 'y'
    bool thenWord = false;      // puis true → branchAction lors de la normalisation
    bool outPrime = false;      // sortie de « x% power » exposée en prime (x′) si true
    bool inlinePopped = false;  // else « ligne plate » adoptant l'instruction suivante
    bool branchAction = false;  // instruction appartenant à une branche then/else adoptée
    std::string orphanThen;     // non vide → « then » sans hôte (raison)
    const CommandDef* cmd = nullptr;   // entrée de la table qui a reconnu la ligne (nullptr = inconnue)
    std::string badMessage;            // Kind::Bad : message d'erreur exact (« Syntaxe : … »)

    std::vector<StmtPtr> children;
    std::vector<StmtPtr> thenBranch;   // instructions de la branche then (fusionnées, triées par ligne)

    const char* kindName() const;
};

struct Program {
    std::vector<StmtPtr> root;         // enfants de la racine (les blocs)
    std::vector<Stmt*>    ordered;     // toutes les instructions, ordre ligne
};

} // namespace hel
