/* ═══════════════════════════════════════════════════════════
   commands.hpp — LA table des commandes de HEL-Lang (étape B, 29/11/2026)

   Règle de Gwenaël : « ajouter une commande doit être simple ».
   Chaque commande est décrite UNE SEULE FOIS, dans une ligne de la
   table (commands.cpp) :
     - sa forme   : l'expression qui reconnaît la ligne (pattern) et
                    la fonction qui range les morceaux dans l'instruction (fill) ;
     - ses vérifications : la fonction appelée par la vérification (check) ;
     - son action : la fonction appelée par le moteur (exec) ; nullptr pour
                    les structures (boucles, if, wait…) que le cœur du moteur gère ;
     - son aide   : la forme à montrer, une phrase d'aide, un exemple, les mots
                    à colorier dans l'éditeur.
   Le parseur, la vérification, le moteur et l'éditeur lisent cette table.
   Le C++ est la seule source de vérité du langage.
   ═══════════════════════════════════════════════════════════ */
#pragma once
#include <regex>
#include <string>
#include <vector>
#include "ast.hpp"

namespace hel {

struct RuntimeState;
struct CheckCtx;

/** Groupes de l'aide (même découpage que la page Notion). */
enum class Family { Condition, Boucle, Donnee, Appareil, Reseau, Attente, Commande, Ecran };
const char* familyName(Family f);     // « conditions », « boucles »…
const char* familyLabel(Family f);    // « Conditions », « Boucles et répétitions »…

/** Résultat de la fonction « fill » : la ligne correspond, ne correspond pas, ou est mal écrite. */
enum class Fill { NoMatch, Ok, Bad };

using FillFn  = Fill (*)(Stmt& s, const std::smatch& m, std::string& badMessage);
using CheckFn = void (*)(const Stmt& s, CheckCtx& c);
using ExecFn  = void (*)(const Stmt& s, RuntimeState& st);

struct CommandDef {
    const char* id;          // nom stable de l'entrée (« start », « x% power »…)
    Kind kind;               // sorte d'instruction produite (Kind::Effect pour une commande simple)
    const char* pattern;     // forme : expression régulière sur toute la ligne (sans le « then » de tête)
    bool icase;              // majuscules et minuscules confondues
    bool wholeLine;          // structure lue AVANT le retrait d'un « then » de tête (boucles, if, else…)
    FillFn fill;             // range les morceaux ; nullptr = rien à ranger
    const char* badPrefix;   // si la forme ne correspond pas mais que la ligne commence ainsi → erreur
    const char* badMessage;  //   … avec ce message (identique à l'ancien éditeur web)
    Family family;           // groupe de l'aide
    const char* words;       // mots à colorier, séparés par des espaces
    const char* syntax;      // forme montrée dans l'aide
    const char* help;        // aide en une phrase
    const char* example;     // exemple (une ou plusieurs lignes)
    bool needsBody;          // la ligne ouvre un bloc qui doit être indenté dessous
    CheckFn check;           // vérification ; nullptr = rien à vérifier
    ExecFn exec;             // action ; nullptr = exécutée par le cœur du moteur (structures)
};

/** La table, dans l'ordre de lecture des lignes (l'ordre compte : la première forme qui correspond gagne). */
const std::vector<CommandDef>& commandTable();
const CommandDef* findCommand(const std::string& id);

/** Reconnaît UNE ligne (texte sans commentaire ni indentation) grâce à la table.
    Ne renvoie jamais nullptr : une ligne non reconnue donne Kind::Unknown. */
std::unique_ptr<Stmt> classifyLine(const std::string& text, int line);

/** Tout ce que l'éditeur (Godot) doit savoir, en JSON : commandes, sondes, fonctions, mots de calcul. */
std::string commandsJson();

/** Mots réservés des calculs (fonctions et mots logiques), sans les commandes. */
const std::vector<std::string>& expressionKeywords();

/** Lecture sûre d'un entier écrit en chiffres (jamais d'exception : un nombre trop grand donne INT_MAX). */
int safeInt(const std::string& digits);

} // namespace hel
