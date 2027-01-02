// zig-quantlib smoke test (C++, links libc++): dates and the TARGET
// calendar, then QuantLib's EquityOption example case (European put,
// S 36, K 40, r 6%, q 0, vol 20%, one year) priced by the analytic
// Black-Scholes engine, checked against the closed form and against the
// example's published value 3.844308; prints OK.
#include <cmath>
#include <iostream>

#include <ql/exercise.hpp>
#include <ql/instruments/vanillaoption.hpp>
#include <ql/pricingengines/vanilla/analyticeuropeanengine.hpp>
#include <ql/processes/blackscholesprocess.hpp>
#include <ql/quotes/simplequote.hpp>
#include <ql/settings.hpp>
#include <ql/termstructures/volatility/equityfx/blackconstantvol.hpp>
#include <ql/termstructures/yield/flatforward.hpp>
#include <ql/time/calendars/target.hpp>
#include <ql/time/daycounters/actual365fixed.hpp>
#include <ql/version.hpp>

using namespace QuantLib;

static double normCdf(double x) { return 0.5 * std::erfc(-x / std::sqrt(2.0)); }

int main() {
    int bad = 0;
    std::cout << "QuantLib " << QL_VERSION << std::endl;

    // calendar: 1 January is a TARGET holiday, 2 and 3 January 1999 a
    // weekend, so one business day after 31 December 1998 is 4 January
    Calendar target = TARGET();
    Date today(15, May, 1998);
    Date next = target.advance(Date(31, December, 1998), 1, Days);
    std::cout << "today " << today << " (" << today.weekday() << "), TARGET +1 after 1998-12-31: " << next
              << std::endl;
    if (today.weekday() != Friday || next != Date(4, January, 1999) || target.isBusinessDay(Date(1, January, 1999))) {
        std::cout << "FAIL: dates or TARGET calendar" << std::endl;
        bad = 1;
    }

    Settings::instance().evaluationDate() = today;
    Date settlement(17, May, 1998);
    Date maturity(17, May, 1999);
    DayCounter dc = Actual365Fixed();
    Real S = 36.0, K = 40.0;
    Rate r = 0.06, q = 0.00;
    Volatility vol = 0.20;

    Handle<Quote> spot(ext::make_shared<SimpleQuote>(S));
    Handle<YieldTermStructure> rTS(ext::make_shared<FlatForward>(settlement, r, dc));
    Handle<YieldTermStructure> qTS(ext::make_shared<FlatForward>(settlement, q, dc));
    Handle<BlackVolTermStructure> volTS(ext::make_shared<BlackConstantVol>(settlement, target, vol, dc));
    auto process = ext::make_shared<BlackScholesMertonProcess>(spot, qTS, rTS, volTS);

    VanillaOption option(ext::make_shared<PlainVanillaPayoff>(Option::Put, K),
                         ext::make_shared<EuropeanExercise>(maturity));
    option.setPricingEngine(ext::make_shared<AnalyticEuropeanEngine>(process));
    Real npv = option.NPV();

    // the closed form over the curves' one year (settlement to maturity)
    double t = dc.yearFraction(settlement, maturity);
    double d1 = (std::log(S / K) + (r - q + 0.5 * vol * vol) * t) / (vol * std::sqrt(t));
    double d2 = d1 - vol * std::sqrt(t);
    double want = K * std::exp(-r * t) * normCdf(-d2) - S * std::exp(-q * t) * normCdf(-d1);
    std::cout.precision(10);
    std::cout << "European put NPV " << npv << ", closed form " << want << ", t " << t << std::endl;
    if (std::fabs(npv - want) > 1e-9 || std::fabs(npv - 3.844308) > 5e-7) {
        std::cout << "FAIL: Black-Scholes price" << std::endl;
        bad = 1;
    }

    // QuantLib's errors are exceptions (QL_REQUIRE): 30 February
    bool threw = false;
    try {
        Date bogus(30, February, 1999);
        (void)bogus;
    } catch (const Error &e) {
        std::cout << "30 February 1999: " << e.what() << std::endl;
        threw = true;
    }
    if (!threw) {
        std::cout << "FAIL: 30 February 1999 raised no QuantLib::Error" << std::endl;
        bad = 1;
    }

    if (bad) return 1;
    std::cout << "OK" << std::endl;
    return 0;
}
