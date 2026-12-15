#pragma once
#include <string>
#include <set>

// The adapter must supply a stable task + answer ID and an explicit state.
// Never infer completion from elapsed time or the wording of a message.
enum class Phase { unknown, composing, generating, completed };
struct Turn {
    std::string task, answer;
    Phase phase = Phase::unknown;
    bool same(const Turn &other) const {
        return !task.empty() && !answer.empty() && task==other.task && answer==other.answer;
    }
};

class Reader {
    Turn previous;
    std::set<std::pair<std::string,std::string>> seen;
public:
    void reset() { previous = {}; }
    bool observe(const Turn &next, bool safeOutput) {
        if (!safeOutput || next.task.empty() || next.answer.empty()) {
            reset();
            return false;
        }
        bool speak = previous.same(next) &&
                     previous.phase == Phase::generating && next.phase == Phase::completed;
        if (next.phase == Phase::completed)
            speak &= seen.emplace(next.task,next.answer).second;
        previous = next;
        return speak;
    }
};
