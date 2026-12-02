// zig-simdjson smoke test: the compiled-in implementations and the one the
// CPU selects at run time (printed), DOM and On-Demand parses through the
// error-code API (the package is built with SIMDJSON_EXCEPTIONS=0, as
// simdjson.pc says), and a malformed document's error. Prints OK.
#include <cstdint>
#include <cstdio>
#include <string>
#include <simdjson.h>

#if SIMDJSON_EXCEPTIONS
#error "simdjson.pc should give -DSIMDJSON_EXCEPTIONS=0"
#endif
#if SIMDJSON_DEVELOPMENT_CHECKS
#error "an optimized consumer of simdjson.pc should not get SIMDJSON_DEVELOPMENT_CHECKS"
#endif

int main() {
    std::string available;
    for (auto impl : simdjson::get_available_implementations()) {
        available += impl->name();
        available += impl->supported_by_runtime_system() ? "(cpu) " : " ";
    }
    // get_active_implementation() is an atomic_ptr; -> picks the
    // implementation for this CPU on first use
    const std::string active(simdjson::get_active_implementation()->name());
    if (active == "unsupported") {
        std::puts("FAIL: no simdjson implementation for this CPU");
        return 1;
    }

    const simdjson::padded_string json(std::string(
        "{\"name\":\"zig-simdjson\",\"values\":[1,2,3,40],\"pi\":3.25,\"nested\":{\"ok\":true}}"));

    simdjson::dom::parser dom;
    simdjson::dom::element doc;
    if (dom.parse(json).get(doc) != simdjson::SUCCESS) {
        std::puts("FAIL: dom parse");
        return 1;
    }
    std::string_view name;
    bool ok = false;
    int64_t sum = 0;
    simdjson::dom::array values;
    if (doc["name"].get(name) || name != "zig-simdjson" || doc["nested"]["ok"].get(ok) || !ok ||
        doc["values"].get(values)) {
        std::puts("FAIL: dom fields");
        return 1;
    }
    for (auto v : values) {
        int64_t x = 0;
        if (v.get(x)) {
            std::puts("FAIL: dom array element");
            return 1;
        }
        sum += x;
    }

    simdjson::ondemand::parser od;
    simdjson::ondemand::document odoc;
    double pi = 0;
    if (od.iterate(json).get(odoc) || odoc["pi"].get(pi) || pi != 3.25) {
        std::puts("FAIL: on-demand parse");
        return 1;
    }

    simdjson::dom::element bad;
    const simdjson::padded_string broken(std::string("{\"a\": [1, 2,}"));
    if (dom.parse(broken).get(bad) == simdjson::SUCCESS) {
        std::puts("FAIL: a malformed document parsed");
        return 1;
    }
    if (sum != 46) {
        std::printf("FAIL: sum %lld\n", static_cast<long long>(sum));
        return 1;
    }
    std::printf("simdjson %s: implementations %sactive %s\n", SIMDJSON_VERSION, available.c_str(),
                active.c_str());
    std::puts("OK");
    return 0;
}
