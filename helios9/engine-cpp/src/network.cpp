/* ═══════════════════════════════════════════════════════════
   network.cpp — LE RÉSEAU entre les ordinateurs du vaisseau (étape D, 29/11/2026)

   Après chaque tick, le chef d'orchestre prend ce que chaque ordinateur a envoyé
   (send, message, alert, respond, reply, approb) et le remet aux destinataires.
   Ils le lisent au tick suivant (1/60 s plus tard). Ce que dit la page Notion :
     - l'IP de l'expéditeur et du destinataire sont indiquées avant le message (§ 5) ;
     - sans destinataire, tout le réseau voit le message (diffusion, § 5) ;
     - approb part comme un message ; la confirmation n'est JAMAIS automatique :
       l'autre ordinateur doit répondre (§ 12) ;
     - si un ordinateur distant est éteint, le PC qui envoie affiche simplement un
       message d'erreur (§ 12, « Erreurs lors de l'exécution »).
   Ce que la page ne dit pas, et qui est écrit pour Gwenaël (LISEZMOI, points 20 à 24) :
   le délai d'un tick, l'ordre de remise, « jamais à soi-même », « to computer ».

   Les ordinateurs en TEST forment un réseau à part : un TEST ne parle jamais aux
   vrais ordinateurs, et les vrais ne voient jamais un TEST.
   ═══════════════════════════════════════════════════════════ */
#include "orchestrator_internal.hpp"
#include "json.hpp"
#include "sensors.hpp"
#include <algorithm>
#include <cmath>
#include <set>

namespace hel {

static std::string quoted(const std::string& text) { return "« " + text + " »"; }

void Orchestrator::routeNetwork() {
    /* Ordre fixe : ordinateurs dans l'ordre de création, messages dans l'ordre d'envoi. */
    for (auto& [senderId, sender] : computers_) {
        if (!sender->exec) continue;
        std::vector<OutMessage> out = sender->exec->takeOutbox();
        if (out.empty()) continue;
        RuntimeState& st = sender->exec->state();
        const bool test = sender->spec.testMode;
        const std::string from = sender->ip();
        for (const OutMessage& m : out) {
            if (m.to == "computer") {
                /* « send temp to computer » (exemple de la page § 1) : la page ne dit pas quel ordinateur
                   c'est. Rien n'est inventé : le message n'est remis à personne, et l'écran le dit. */
                st.emit("warn", "[réseau] ligne " + std::to_string(m.line) + " : « to computer » n'est pas une adresse définie — message "
                        + quoted(m.text) + " non remis (écrivez l'adresse de l'ordinateur)");
                st.evt(EngineEvent{ "undelivered", m.line, m.text, 0, { { "to", m.to }, { "message", m.text }, { "reason", "adresse non définie" } } });
                if (m.approbId) sender->exec->markApprobSent(m.approbId, ticks_, false);
                continue;
            }
            const bool broadcast = m.to == "network";
            int delivered = 0;
            bool addressExists = false, addressOnline = false;
            for (auto& [rid, r] : computers_) {
                if (rid == senderId) continue;                    // jamais à soi-même
                if (r->spec.testMode != test) continue;           // TEST et vrai réseau ne se mélangent pas
                if (!broadcast && r->ip() != m.to) continue;
                addressExists = true;
                if (r->online) addressOnline = true;
                if (!r->online || !r->live()) continue;           // hors ligne, arrêté, fini : injoignable
                Message msg{ m.type, from, m.text, ticks_ };
                r->exec->deliver(msg);
                ++delivered;
            }
            if (m.approbId) sender->exec->markApprobSent(m.approbId, ticks_, delivered > 0);
            if (broadcast || delivered > 0) continue;            // une diffusion sans auditeur n'est pas une erreur
            if (test) {
                st.emit("dim", "[réseau TEST] " + m.to + (addressExists ? " ne tourne pas dans ce TEST" : " n'est pas dans ce TEST")
                        + " : message " + quoted(m.text) + " non remis (simulation)");
                st.evt(EngineEvent{ "undelivered", m.line, m.text, 0, { { "to", m.to }, { "message", m.text }, { "reason", "absent du TEST" } } });
                continue;
            }
            /* Notion § 12 : ressource indisponible → le PC qui exécute affiche un message d'erreur.
               L'envoi est déjà fait : le programme continue (point 22 du LISEZMOI). */
            const std::string why = !addressExists ? "aucun ordinateur à cette adresse"
                                  : !addressOnline ? "hors ligne" : "son programme ne tourne pas";
            const std::string text = "Ordinateur " + m.to + " injoignable (" + why + ") — message " + quoted(m.text) + " non remis";
            st.emit("err", "Error at line " + std::to_string(m.line) + ": " + text);
            st.log.push_back({ st.ticks, "Erreur ligne " + std::to_string(m.line) + " : " + text });
            st.evt(EngineEvent{ "undelivered", m.line, m.text, 0, { { "to", m.to }, { "message", m.text }, { "reason", why } } });
        }
    }
}

bool Orchestrator::setOnline(int id, bool isOnline) {
    Computer* c = find(id);
    if (!c) return false;
    c->online = isOnline;
    return true;
}

bool Orchestrator::online(int id) const {
    const Computer* c = find(id);
    return c && c->online;
}

static std::string jsonNumberOrNull(bool has, double v) {
    return has ? numberToText(v) : std::string("null");
}

std::string Orchestrator::devicesJson(int id) const {
    const Computer* c = find(id);
    if (!c) return "{\"id\":" + std::to_string(id) + ",\"exists\":false,\"devices\":[]}";
    /* Ordre : la table du jeu (dans l'ordre donné), puis — en TEST sans table — la liste de
       démonstration et les appareils réglés par le programme. */
    std::vector<std::string> names;
    std::set<std::string> seen;
    auto add = [&](const std::string& n) { if (n != "*" && seen.insert(n).second) names.push_back(n); };
    for (const auto& d : c->spec.devices) add(d);
    std::vector<std::string> nominalNames;
    for (const auto& [n, w] : c->spec.nominalPower) { (void)w; nominalNames.push_back(n); }
    std::sort(nominalNames.begin(), nominalNames.end());
    for (const auto& n : nominalNames) add(n);
    const RuntimeState* st = c->exec ? &c->exec->state() : nullptr;
    if (!c->exactDevices()) {
        for (const auto& m : MACHINES) add(m);
        if (st) {
            std::vector<std::string> more;
            for (const auto& [n, v] : st->machines) { (void)v; if (!seen.count(n)) more.push_back(n); }
            for (const auto& [n, v] : st->powers) { (void)v; if (!seen.count(n)) more.push_back(n); }
            std::sort(more.begin(), more.end());
            for (const auto& n : more) add(n);
        }
    }
    std::string out = "{\"id\":" + std::to_string(id) + ",\"exists\":true,\"exact\":" + (c->exactDevices() ? "true" : "false") + ",\"devices\":[";
    for (size_t i = 0; i < names.size(); ++i) {
        const std::string& n = names[i];
        std::string state = "off";
        bool hasPower = false; double power = 0.0;
        if (st) {
            auto m = st->machines.find(n);
            if (m != st->machines.end()) state = m->second;
            auto p = st->powers.find(n);
            if (p != st->powers.end()) { hasPower = true; power = p->second; }
        }
        auto nom = c->spec.nominalPower.find(n);
        if (nom == c->spec.nominalPower.end()) nom = c->spec.nominalPower.find("*");
        const bool hasNominal = nom != c->spec.nominalPower.end();
        if (i) out += ",";
        out += "{\"name\":" + jsonString(n) + ",\"state\":" + jsonString(state)
             + ",\"power\":" + jsonNumberOrNull(hasPower, power)
             + ",\"nominal\":" + jsonNumberOrNull(hasNominal, hasNominal ? nom->second : 0.0) + "}";
    }
    out += "]}";
    return out;
}

} // namespace hel
