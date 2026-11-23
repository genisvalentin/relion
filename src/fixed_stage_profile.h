#ifndef RELION_FIXED_STAGE_PROFILE_H
#define RELION_FIXED_STAGE_PROFILE_H

#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>
#include <unistd.h>

// MPI coordinator-thread diagnostics only. No device synchronization, MPI calls,
// or output inside measured regions. Raw Linux steady-clock epochs are comparable
// only within one host/time namespace; the report checks this and barrier causality.
namespace fixed_stage_profile
{
inline std::int64_t now()
{
    return std::chrono::duration_cast<std::chrono::nanoseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
}

struct Event
{
    int iteration;
    const char *kind, *stage;
    std::int64_t begin, end;
};

class Trace;
inline Trace *&active()
{
    static thread_local Trace *trace = nullptr;
    return trace;
}

class Trace
{
public:
    explicit Trace(int rank) : rank(rank)
    {
        const char *path = std::getenv("RELION_FIXED_STAGE_PROFILE");
        if (path && *path)
        {
            prefix = path;
            events.reserve(32768);
        }
    }

    void beginIteration(int iteration)
    {
        if (prefix.empty()) return;
        this->iteration = iteration;
        active() = this;
        step("iteration_entry_barrier");
    }

    void step(const char *next)
    {
        const auto t = now();
        if (stage) add("stage", stage, start, t);
        stage = next;
        start = t;
    }

    void endIteration()
    {
        if (active() != this) return;
        step(nullptr);
        active() = nullptr;
    }

    void add(const char *kind, const char *label, std::int64_t begin, std::int64_t end)
    {
        events.push_back({iteration, kind, label, begin, end});
    }

    void flush() const
    {
        if (prefix.empty()) return;
        const auto path = prefix + ".rank" + std::to_string(rank) + ".tsv";
        std::ofstream out(path);
        char host[256] = {}, ns[128] = {};
        if (gethostname(host, sizeof(host)-1) != 0) host[0] = '\0';
        const auto size = readlink("/proc/self/ns/time", ns, sizeof(ns)-1);
        if (size < 0) ns[0] = '\0';
        out << "# fixed-stage-v1\t" << rank << '\t' << host << '\t' << ns << '\n';
        out << "iteration\tkind\tstage\tbegin_ns\tend_ns\n";
        for (const auto &e : events)
            out << e.iteration << '\t' << e.kind << '\t' << e.stage << '\t'
                << e.begin << '\t' << e.end << '\n';
        out.close();
        if (!out) std::cerr << "Could not write fixed stage trace: " << path << std::endl;
    }

private:
    int rank, iteration = 0;
    std::string prefix;
    std::vector<Event> events;
    const char *stage = nullptr;
    std::int64_t start = 0;
};

inline void step(const char *stage)
{
    if (auto *trace = active()) trace->step(stage);
}

struct Iteration
{
    Trace &trace;
    Iteration(Trace &trace, int iteration) : trace(trace) { trace.beginIteration(iteration); }
    ~Iteration() { trace.endIteration(); }
};

class Scope
{
public:
    explicit Scope(const char *label) : trace(active()), label(label), start(trace ? now() : 0) {}
    ~Scope() { stop(); }
    void stop()
    {
        if (trace)
        {
            trace->add("nested", label, start, now());
            trace = nullptr;
        }
    }
    Scope(const Scope &) = delete;
    Scope &operator=(const Scope &) = delete;
private:
    Trace *trace;
    const char *label;
    std::int64_t start;
};
}
#endif
