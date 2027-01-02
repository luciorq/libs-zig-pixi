// zig-opencv smoke test (C++, links libc++): a 96x96 BGR image through
// every codec OpenCV uses from the zig-* packages (PNG, JPEG, TIFF, WebP,
// JPEG 2000) and its own BMP and PNM, in memory (lossless ones exactly,
// lossy ones within a mean difference of 16 per sample);
// imgproc (Canny) and photo (stylization, as CRAN's opencv and
// rip.opencv call); xfeatures2d keypoints (opencv's
// HarrisLaplaceFeatureDetector and FASTForPointSet); a QR code encoded by
// QRCodeEncoder and decoded by QRCodeDetector (OpenCV's bundled quirc) and
// by opencv_contrib's WeChatQRCode without model files (what opencv
// calls); ml (a k-nearest classifier); objdetect's HOG people detector
// coefficients; the parallel framework in the build information. Prints
// OK.
#include <cstdio>
#include <string>
#include <vector>

#include <opencv2/opencv.hpp>
#include <opencv2/wechat_qrcode.hpp>
#include <opencv2/xfeatures2d.hpp>

static int fail(const std::string &what) {
    std::printf("FAIL: %s\n", what.c_str());
    return 1;
}

int main() {
    std::printf("OpenCV %s\n", CV_VERSION);
    cv::Mat img(96, 96, CV_8UC3, cv::Scalar(255, 255, 255));
    cv::rectangle(img, cv::Point(10, 12), cv::Point(80, 70), cv::Scalar(0, 0, 255), cv::FILLED);
    cv::circle(img, cv::Point(48, 48), 18, cv::Scalar(0, 160, 0), cv::FILLED);
    cv::line(img, cv::Point(0, 90), cv::Point(95, 20), cv::Scalar(200, 40, 10), 3);

    struct Codec { const char *ext; bool lossless; };
    const Codec codecs[] = {{".png", true}, {".jpg", false}, {".tiff", true}, {".webp", false},
                            {".jp2", false}, {".bmp", true}, {".ppm", true}};
    for (const Codec &c : codecs) {
        std::vector<uchar> buf;
        if (!cv::imencode(c.ext, img, buf) || buf.empty()) return fail(std::string("imencode ") + c.ext);
        cv::Mat back = cv::imdecode(buf, cv::IMREAD_COLOR);
        if (back.empty() || back.size() != img.size() || back.type() != img.type())
            return fail(std::string("imdecode ") + c.ext);
        // lossless: identical; lossy: mean absolute difference per sample
        double maxd = cv::norm(img, back, cv::NORM_INF);
        double mean = cv::norm(img, back, cv::NORM_L1) / (double)(img.total() * img.channels());
        if (c.lossless ? maxd != 0 : mean > 16) return fail(std::string("round trip ") + c.ext);
        std::printf("%s: %zu bytes, max difference %g, mean %.2f\n", c.ext, buf.size(), maxd, mean);
    }

    cv::Mat gray, edges, sty;
    cv::cvtColor(img, gray, cv::COLOR_BGR2GRAY);
    cv::Canny(gray, edges, 50, 150);
    if (cv::countNonZero(edges) == 0) return fail("Canny found no edges");
    cv::stylization(img, sty);
    if (sty.size() != img.size()) return fail("stylization");

    std::vector<cv::KeyPoint> kp;
    cv::xfeatures2d::HarrisLaplaceFeatureDetector::create()->detect(gray, kp);
    std::vector<cv::KeyPoint> fast = {cv::KeyPoint(10.f, 12.f, 7.f), cv::KeyPoint(80.f, 70.f, 7.f)};
    cv::xfeatures2d::FASTForPointSet(gray, fast, 10, true);
    std::printf("HarrisLaplace: %zu keypoints, FASTForPointSet: %zu\n", kp.size(), fast.size());

    const std::string text = "zig-opencv 4.x";
    cv::Mat qr;
    cv::QRCodeEncoder::create()->encode(text, qr);
    if (qr.empty()) return fail("QRCodeEncoder");
    cv::resize(qr, qr, cv::Size(), 8, 8, cv::INTER_NEAREST);
    cv::copyMakeBorder(qr, qr, 32, 32, 32, 32, cv::BORDER_CONSTANT, cv::Scalar(255));
    cv::QRCodeDetector det;
    std::string got = det.detectAndDecode(qr);
    if (got != text) return fail("QRCodeDetector decoded '" + got + "'");
    cv::wechat_qrcode::WeChatQRCode wq;
    std::vector<std::string> res = wq.detectAndDecode(qr);
    if (res.empty() || res[0] != text) return fail("WeChatQRCode");
    std::printf("QR code: '%s' (QRCodeDetector, WeChatQRCode)\n", got.c_str());

    cv::Mat samples = (cv::Mat_<float>(4, 2) << 0, 0, 0, 1, 10, 10, 10, 11);
    cv::Mat labels = (cv::Mat_<int>(4, 1) << 0, 0, 1, 1);
    cv::Ptr<cv::ml::KNearest> knn = cv::ml::KNearest::create();
    knn->train(samples, cv::ml::ROW_SAMPLE, labels);
    cv::Mat query = (cv::Mat_<float>(1, 2) << 9, 9), out;
    if (knn->findNearest(query, 1, out) != 1.f) return fail("KNearest");

    if (cv::HOGDescriptor::getDefaultPeopleDetector().empty()) return fail("HOG people detector");

    const std::string info = cv::getBuildInformation();
    const size_t at = info.find("Parallel framework:");
    if (at == std::string::npos) return fail("no parallel framework in the build information");
    std::printf("%s, %d threads\n", info.substr(at, info.find('\n', at) - at).c_str(), cv::getNumThreads());

    std::printf("OK\n");
    return 0;
}
