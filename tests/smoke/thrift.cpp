// zig-thrift smoke test: a TMemoryBuffer write/read round trip,
// TApplicationException and TTransportException. Only headers that do not
// include Boost (thrift/TUuid.h and the protocol headers do; the test has
// no Boost headers). Prints OK.
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <thrift/Thrift.h>
#include <thrift/TApplicationException.h>
#include <thrift/TToString.h>
#include <thrift/transport/TBufferTransports.h>
#include <thrift/transport/TTransportException.h>

using apache::thrift::TApplicationException;
using apache::thrift::transport::TMemoryBuffer;
using apache::thrift::transport::TTransportException;

int main() {
    auto buf = std::make_shared<TMemoryBuffer>();
    const std::string msg = "zig-thrift smoke test: the quick brown fox";
    buf->write(reinterpret_cast<const uint8_t*>(msg.data()), static_cast<uint32_t>(msg.size()));
    if (buf->available_read() != msg.size() || buf->getBufferAsString() != msg) {
        std::puts("FAIL: TMemoryBuffer write");
        return 1;
    }
    char out[64] = {0};
    uint32_t got = buf->read(reinterpret_cast<uint8_t*>(out), static_cast<uint32_t>(msg.size()));
    if (got != msg.size() || std::memcmp(out, msg.data(), msg.size()) != 0 || buf->available_read() != 0) {
        std::puts("FAIL: TMemoryBuffer read");
        return 1;
    }

    try {
        throw TApplicationException(TApplicationException::PROTOCOL_ERROR, "bad frame");
    } catch (const TApplicationException& e) {
        if (e.getType() != TApplicationException::PROTOCOL_ERROR || std::string(e.what()) != "bad frame") {
            std::puts("FAIL: TApplicationException");
            return 1;
        }
    }
    // reading past the end of a buffer throws END_OF_FILE
    bool threw = false;
    try {
        buf->readAll(reinterpret_cast<uint8_t*>(out), 4);
    } catch (const TTransportException& e) {
        threw = e.getType() == TTransportException::END_OF_FILE;
    }
    if (!threw) {
        std::puts("FAIL: no END_OF_FILE TTransportException");
        return 1;
    }
    std::printf("thrift: %u bytes through TMemoryBuffer, %s\n", got, apache::thrift::to_string(42).c_str());
    std::puts("OK");
    return 0;
}
