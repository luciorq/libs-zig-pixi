// zig-arrow smoke test, memory pool (slice5 D150): Arrow's default memory
// pool is mimalloc (zig-mimalloc through patch 0002), not the system
// allocator. Prints arrow::GetBuildInfo()'s version and package kind,
// SupportedMemoryBackendNames() and default_memory_pool()->backend_name();
// allocates, writes, reallocates and frees 64-byte aligned buffers through
// the pool (bytes_allocated back to where it was), builds a 1M-element
// Int64Array with the pool, and allocates from four std::threads at once.
// Exits nonzero unless the backend is "mimalloc" and "mimalloc" is listed
// first (Arrow's preference). Arrow 26's headers need C++20: compiled with
// -std=c++20 outside pkgtest (slice4 D143). No network; prints OK.
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <string>
#include <thread>
#include <vector>

#include <arrow/api.h>
#include <arrow/config.h>
#include <arrow/memory_pool.h>

static int failures = 0;

static void check(bool cond, const std::string& what) {
    if (!cond) {
        std::cout << "FAIL: " << what << std::endl;
        ++failures;
    }
}

int main() {
    const arrow::BuildInfo& bi = arrow::GetBuildInfo();
    std::cout << "Arrow " << bi.version_string << " package kind '" << bi.package_kind
              << "' compiler " << bi.compiler_id << " " << bi.compiler_version << std::endl;
    if (const char* env = std::getenv("ARROW_DEFAULT_MEMORY_POOL")) {
        std::cout << "note: ARROW_DEFAULT_MEMORY_POOL=" << env << " is set" << std::endl;
    }

    std::vector<std::string> names = arrow::SupportedMemoryBackendNames();
    std::cout << "SupportedMemoryBackendNames:";
    for (const auto& n : names) std::cout << " " << n;
    std::cout << std::endl;
    check(!names.empty() && names.front() == "mimalloc",
          "mimalloc is not the first supported backend");

    arrow::MemoryPool* pool = arrow::default_memory_pool();
    std::cout << "default_memory_pool()->backend_name(): " << pool->backend_name() << std::endl;
    check(pool->backend_name() == "mimalloc", "default pool backend is not mimalloc");

    arrow::MemoryPool* mi = nullptr;
    arrow::Status st = arrow::mimalloc_memory_pool(&mi);
    check(st.ok() && mi != nullptr, "mimalloc_memory_pool: " + st.ToString());
    check(mi == pool, "default pool is not the mimalloc pool");

    // aligned allocate / write / reallocate (contents kept) / free
    const int64_t before = pool->bytes_allocated();
    uint8_t* p = nullptr;
    st = pool->Allocate(1 << 20, 64, &p);
    check(st.ok() && p != nullptr, "Allocate 1 MiB: " + st.ToString());
    if (p) {
        check(reinterpret_cast<uintptr_t>(p) % 64 == 0, "Allocate is not 64-byte aligned");
        std::memset(p, 0xA5, 1 << 20);
        check(pool->bytes_allocated() >= before + (1 << 20), "bytes_allocated did not grow");
        st = pool->Reallocate(1 << 20, 4 << 20, 64, &p);
        check(st.ok() && p != nullptr, "Reallocate to 4 MiB: " + st.ToString());
        if (p) {
            check(reinterpret_cast<uintptr_t>(p) % 64 == 0, "Reallocate is not 64-byte aligned");
            check(p[0] == 0xA5 && p[(1 << 20) - 1] == 0xA5, "Reallocate lost contents");
            p[(4 << 20) - 1] = 1;
            pool->Free(p, 4 << 20, 64);
        }
    }
    check(pool->bytes_allocated() == before, "bytes_allocated not back after Free");

    // an array built with the pool
    {
        arrow::Int64Builder b(pool);
        const int64_t n = 1000000;
        st = b.Reserve(n);
        check(st.ok(), "Reserve: " + st.ToString());
        for (int64_t i = 0; i < n; ++i) b.UnsafeAppend(i);
        std::shared_ptr<arrow::Array> arr;
        st = b.Finish(&arr);
        check(st.ok() && arr && arr->length() == n, "Int64Builder::Finish: " + st.ToString());
        if (arr) {
            auto ints = std::static_pointer_cast<arrow::Int64Array>(arr);
            int64_t sum = 0;
            for (int64_t i = 0; i < ints->length(); ++i) sum += ints->Value(i);
            check(sum == n * (n - 1) / 2, "array sum");
            std::cout << "Int64Array of " << n << " values, pool bytes_allocated "
                      << pool->bytes_allocated() << std::endl;
        }
    }
    check(pool->bytes_allocated() == before, "bytes_allocated not back after the array");

    // four threads allocating and freeing at once
    std::vector<std::thread> ts;
    std::vector<int> ok(4, 1);
    for (int t = 0; t < 4; ++t) {
        ts.emplace_back([pool, t, &ok] {
            for (int i = 0; i < 2000; ++i) {
                uint8_t* q = nullptr;
                int64_t sz = 64 + (i % 97) * 1024;
                if (!pool->Allocate(sz, 64, &q).ok() || !q) { ok[t] = 0; return; }
                q[0] = static_cast<uint8_t>(t);
                q[sz - 1] = static_cast<uint8_t>(i);
                if (q[0] != t) ok[t] = 0;
                pool->Free(q, sz, 64);
            }
        });
    }
    for (auto& th : ts) th.join();
    for (int t = 0; t < 4; ++t) check(ok[t] == 1, "thread " + std::to_string(t) + " allocation failed");
    check(pool->bytes_allocated() == before, "bytes_allocated not back after the threads");
    std::cout << "pool max_memory " << pool->max_memory() << ", total_bytes_allocated "
              << pool->total_bytes_allocated() << ", num_allocations "
              << pool->num_allocations() << std::endl;

    if (failures) {
        std::cout << failures << " check(s) failed" << std::endl;
        return 1;
    }
    std::cout << "OK" << std::endl;
    return 0;
}
