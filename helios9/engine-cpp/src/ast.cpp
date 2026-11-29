#include "ast.hpp"
#include "commands.hpp"
namespace hel {
const char* Stmt::kindName() const {
    switch (kind) {
        case Kind::Always: return "always";
        case Kind::Repeat: return "repeat";
        case Kind::While: return "while";
        case Kind::If: return "if"; case Kind::ElseIf: return "elseIf"; case Kind::Else: return "else"; case Kind::Then: return "then";
        case Kind::CreateCommand: return "createCommand";
        case Kind::Check: return "check";
        case Kind::Ask: return "ask";
        case Kind::Start: return "start"; case Kind::Stop: return "stop";
        case Kind::Put: return "put";
        case Kind::Sup: return "sup";
        case Kind::Send: return "send";
        case Kind::Receive: return "receive"; case Kind::ReceiveOnly: return "receiveOnly";
        case Kind::Respond: return "respond"; case Kind::Reply: return "reply";
        case Kind::Wait: return "wait";
        case Kind::Unwait: return "unwait";
        case Kind::Break: return "break"; case Kind::Continue: return "continue";
        case Kind::Pause: return "pause"; case Kind::Resume: return "resume"; case Kind::Return: return "return";
        case Kind::Assign: return "assign"; case Kind::Call: return "call";
        case Kind::Power: return "power";
        case Kind::Approb: return "approb";
        case Kind::Confirm: return "confirm";
        case Kind::Log: return "log";
        case Kind::Show: return "show"; case Kind::ShowLog: return "show log";
        case Kind::ClearLog: return "clear log"; case Kind::ClearScreen: return "clear screen";
        case Kind::Effect: return cmd ? cmd->id : "effect";
        case Kind::Bad: return "bad";
        case Kind::Unknown: return "unknown";
    }
    return "?";
}
} // namespace hel
