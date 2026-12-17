# ooSockets' chapter of the ooRexx documentation

`rexxextensions/` holds a chapter for ooRexx's *Rexx Extensions Library
Reference* (`docs/trunk/rexxextensions` in ooRexx's Subversion
repository), written in the style of the chapters already there
(`logicalwrapper.xml`, `jsoncls.xml`, `yamlcls.xml`), so that it can go
into ooRexx together with the classes. The paths below `rexxextensions/`
are the same as in ooRexx's tree:

| File | What it is |
|---|---|
| `en-US/socketscls.xml` | the chapter (DocBook 4.5), *Sockets (Package "oosockets.cls")* |
| `en-US/images/sockets.ebnf` | the grammar of the syntax diagrams |
| `en-US/images/sockets/*.svg` | the 161 diagrams the chapter shows |

Checked against docs/trunk r13721 (1/12/2026).

## Adding it to the book

`integration/apply-docs.sh <working copy of docs/trunk>` copies the files
to the same places and includes the chapter in
`rexxextensions/en-US/rexxextensions.xml`, in alphabetical order (after
`logicalwrapper.xml`).

## Building

With the highlighting variant of ooRexx's build tools,
`docs/trunk/tools/bldoc_orx/hl*.rex`, which use the Rexx Parser that comes
with ooRexx (r13570 and later; no other Parser on `REXX_PATH`), and
`xsltproc`, Apache FOP and the DocBook XSL style sheets (Ubuntu: `apt-get
install xsltproc fop docbook-xsl docbook-xml`); `docs/trunk/oorexx` must be
there too (the common content):

```sh
cd docs/trunk/tools/bldoc_orx
rexx docpath.rex /path/to/docs/trunk
rexx hldocprep.rex rexxextensions
rexx hldoc2pdf.rex            # pdf_files/rexxextensions.pdf
rexx hldoc2HTML.rex           # html_folders/rexxextensions/
```

Built so on 1/12/2026 (Ubuntu 24.04, ooRexx trunk r13721 with ooSockets in
its tree, its Rexx Parser 1.0): 18 blocks of the chapter highlighted, the
PDF made (113 pages, the chapter is chapter 6), no warning that names the
chapter.

## The examples

Every example is an `<example id="exa...">` with a title, so that it can be
referred to. The examples of *The Classes at a Glance* are complete programs;
since the highlighter takes no markup inside a listing, the links to the
methods they use follow each one (*In the reference*).
`probes/doc-examples/run.sh` runs all of them, taken from the XML: run it
after changing one.

## The syntax diagrams

Drawn with `docs/trunk/tools/RailRoadDiagrams/ebnf2svg.rex` (since
November 2026 ooRexx's own tool; no Java), from `en-US/images/`:

```sh
rexx .../tools/RailRoadDiagrams/ebnf2svg.rex --out sockets sockets.ebnf
```

## Keeping it current

The chapter describes the classes as they are, and changes with them, in
the same commit.
