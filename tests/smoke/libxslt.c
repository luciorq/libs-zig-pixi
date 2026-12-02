/* zig-libxslt smoke test: an in-memory stylesheet transforms an in-memory
   document: an xsl:template with xsl:for-each and xsl:sort, an xsl:key
   lookup, and EXSLT str:tokenize, math:max and date:year (libexslt
   registered with exsltRegisterAll); the serialized result is compared
   with the expected text; prints OK. Offline. */
#include <stdio.h>
#include <string.h>
#include <libxml/parser.h>
#include <libxml/tree.h>
#include <libxslt/xslt.h>
#include <libxslt/xsltInternals.h>
#include <libxslt/transform.h>
#include <libxslt/xsltutils.h>
#include <libexslt/exslt.h>

static const char doc_xml[] =
    "<items>"
    "<item id='b' n='2'>beta</item>"
    "<item id='a' n='7'>alpha</item>"
    "<item id='c' n='5'>gamma</item>"
    "<list>x,y,z</list>"
    "</items>";

static const char xsl_xml[] =
    "<xsl:stylesheet version='1.0'"
    " xmlns:xsl='http://www.w3.org/1999/XSL/Transform'"
    " xmlns:str='http://exslt.org/strings'"
    " xmlns:math='http://exslt.org/math'"
    " xmlns:date='http://exslt.org/dates-and-times'"
    " extension-element-prefixes='str math date'>"
    "<xsl:output method='text'/>"
    "<xsl:key name='byid' match='item' use='@id'/>"
    "<xsl:template match='/items'>"
    "<xsl:for-each select='item'><xsl:sort select='.'/><xsl:value-of select='.'/>;</xsl:for-each>"
    "|<xsl:value-of select=\"key('byid','c')\"/>"
    "|<xsl:for-each select='str:tokenize(list, \",\")'><xsl:value-of select='.'/>.</xsl:for-each>"
    "|<xsl:value-of select='math:max(item/@n)'/>"
    "|<xsl:value-of select=\"date:year('2024-03-01')\"/>"
    "</xsl:template>"
    "</xsl:stylesheet>";

static const char want[] = "alpha;beta;gamma;|gamma|x.y.z.|7|2024";

int main(void) {
    int bad = 0;
    printf("libxslt %s (libxml2 %s, libexslt %s)\n", xsltEngineVersion,
           xmlParserVersion, exsltLibraryVersion);
    xmlInitParser();
    exsltRegisterAll();
    xmlDocPtr sdoc = xmlReadMemory(xsl_xml, (int)strlen(xsl_xml), "s.xsl", NULL, 0);
    xsltStylesheetPtr style = sdoc ? xsltParseStylesheetDoc(sdoc) : NULL;
    xmlDocPtr doc = xmlReadMemory(doc_xml, (int)strlen(doc_xml), "d.xml", NULL, 0);
    if (!style || !doc) {
        printf("FAIL: parse (stylesheet %p, document %p)\n", (void *)style, (void *)doc);
        return 1;
    }
    xmlDocPtr res = xsltApplyStylesheet(style, doc, NULL);
    xmlChar *out = NULL;
    int len = 0;
    if (!res || xsltSaveResultToString(&out, &len, res, style) != 0 || !out) {
        printf("FAIL: transform\n");
        bad++;
    } else if (strcmp((const char *)out, want) != 0) {
        printf("FAIL: result \"%s\", want \"%s\"\n", (const char *)out, want);
        bad++;
    } else {
        printf("result: %s\n", (const char *)out);
    }
    xmlFree(out);
    xmlFreeDoc(res);
    xmlFreeDoc(doc);
    xsltFreeStylesheet(style);
    xsltCleanupGlobals();
    xmlCleanupParser();
    if (bad) return 1;
    printf("OK\n");
    return 0;
}
