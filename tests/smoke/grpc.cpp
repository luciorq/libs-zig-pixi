// zig-grpc smoke (slice11 D327): gRPC's version against the header, a
// server on an ephemeral loopback port and a channel that connects to it,
// and a channel to a port nothing listens on that does not (loopback
// only, no network). Prints OK on success.
#include <grpcpp/grpcpp.h>
#include <grpcpp/version_info.h>
#include <grpcpp/generic/callback_generic_service.h>
#include <grpc/grpc.h>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>

int main() {
  std::string v = grpc::Version();
  if (v.empty() || v != GRPC_CPP_VERSION_STRING) {
    std::printf("grpc++ version %s, header %s\n", v.c_str(), GRPC_CPP_VERSION_STRING);
    return 1;
  }
  const char *core = grpc_version_string();
  // a server on an ephemeral loopback port with a callback generic service
  // (gRPC starts no server without one; it handles nothing here, a
  // connection is enough), and a channel that connects to it
  grpc::CallbackGenericService generic;
  grpc::ServerBuilder builder;
  builder.RegisterCallbackGenericService(&generic);
  int port = 0;
  builder.AddListeningPort("127.0.0.1:0", grpc::InsecureServerCredentials(), &port);
  std::unique_ptr<grpc::Server> server = builder.BuildAndStart();
  bool up = server != nullptr && port > 0;
  bool connected = false;
  if (up) {
    auto ch = grpc::CreateChannel("127.0.0.1:" + std::to_string(port), grpc::InsecureChannelCredentials());
    connected = ch->WaitForConnected(std::chrono::system_clock::now() + std::chrono::seconds(10));
  }
  // a channel to a port nothing listens on does not connect before its
  // deadline
  auto none = grpc::CreateChannel("127.0.0.1:1", grpc::InsecureChannelCredentials());
  bool refused = !none->WaitForConnected(std::chrono::system_clock::now() + std::chrono::milliseconds(300));
  if (server) server->Shutdown();
  bool ok = up && connected && refused;
  std::printf("grpc++ %s (core %s): server port %d, connected %d, refused %d\n", v.c_str(), core, port, (int)connected, (int)refused);
  std::printf("%s\n", ok ? "OK" : "FAIL");
  return ok ? 0 : 1;
}
