/* version.hpp — la version du moteur HEL-Lang, écrite à un seul endroit (étape G, 29/11/2026).
   0.10 : noms composés ; 0.11 : vérification en C++ + table des commandes ; 0.12 : moteur pas à pas + chef
   d'orchestre ; 0.13 : appareils du jeu, réseau, UPLOAD ; 0.14 : branché dans le jeu, extension « lumiere » ;
   0.15 : mesures et moteur plus rapide (mêmes résultats), événements qu'on peut couper (le jeu) ;
   0.16 (02/12) : réponses de Gwenaël : send … frequency (n) répété sans bloquer, if message approb
   une seule fois par message, « send … to network » refusé.
   0.17 (04/12) : les capteurs posés dans l'atelier sont des sondes données par le jeu (ask radar1…). */
#pragma once
#define HEL_ENGINE_VERSION "hel-engine 0.17.0-cpp"
