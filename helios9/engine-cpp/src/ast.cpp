#include "ast.hpp"
namespace hel {
const char* Stmt::kindName() const {
    switch (kind) {
        case Kind::Always: return "always"; case Kind::AlwaysBad: return "always-bad";
        case Kind::Repeat: return "repeat"; case Kind::RepeatBad: return "repeat-bad";
        case Kind::While: return "while"; case Kind::WhileBad: return "while-bad";
        case Kind::If: return "if"; case Kind::ElseIf: return "elseIf"; case Kind::Else: return "else"; case Kind::Then: return "then";
        case Kind::CreateCommand: return "createCommand";
        case Kind::Check: return "check"; case Kind::CheckBad: return "check-bad";
        case Kind::Ask: return "ask"; case Kind::AskBad: return "ask-bad";
        case Kind::Start: return "start"; case Kind::Stop: return "stop"; case Kind::MachineBad: return "machine-bad";
        case Kind::Put: return "put"; case Kind::PutBad: return "put-bad";
        case Kind::Sup: return "sup"; case Kind::SupBad: return "sup-bad";
        case Kind::Send: return "send"; case Kind::SendBad: return "send-bad";
        case Kind::Receive: return "receive"; case Kind::ReceiveBad: return "receive-bad"; case Kind::ReceiveOnly: return "receiveOnly";
        case Kind::Respond: return "respond"; case Kind::Reply: return "reply";
        case Kind::Wait: return "wait"; case Kind::WaitBad: return "wait-bad";
        case Kind::Unwait: return "unwait"; case Kind::UnwaitBad: return "unwait-bad";
        case Kind::Break: return "break"; case Kind::Continue: return "continue";
        case Kind::Pause: return "pause"; case Kind::Resume: return "resume"; case Kind::Return: return "return";
        case Kind::Assign: return "assign"; case Kind::Call: return "call";
        case Kind::Power: return "power"; case Kind::PowerBad: return "power-bad";
        case Kind::Approb: return "approb"; case Kind::ApprobBad: return "approb-bad";
        case Kind::Confirm: return "confirm"; case Kind::ConfirmBad: return "confirm-bad";
        case Kind::Log: return "log"; case Kind::LogBad: return "log-bad";
        case Kind::Show: return "show"; case Kind::ShowLog: return "show log";
        case Kind::ClearLog: return "clear log"; case Kind::ClearScreen: return "clear screen";
        case Kind::Unknown: return "unknown";
    }
    return "?";
}
} // namespace hel
