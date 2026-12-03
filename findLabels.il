; Made by Peter Jeon
; findLabels.il 3.69 - Device, Net & Label Finder (Virtuoso schematic/layout)
;
; Load:  load("<path>/findLabels.il")      (e.g. in .cdsinit)
;
; Keys:
;   Keypad 1  select in schematic + press (save) -> press in layout (find)
;   Keypad 3  select in layout + press (save) -> press in schematic (find)
;   Keypad 2  mode: CURRENT (this cell) / CURRENT TO BOTTOM (all levels)
;   Keypad .  clear Finder marks
;
; To use your own keys: search /KP in this file to find the hiSetBindKey
; lines (KEY SETTINGS, end of file) and put ; in front of them.
;
; Settings are the "fl... =" lines below. flVerbose=t prints every step;
; flPrintLastReport() shows the last search again.

unless(boundp('flHilightRecords) flHilightRecords=nil)
unless(boundp('flProbeRecords) flProbeRecords=nil)
unless(boundp('flSelectionRecords) flSelectionRecords=nil)
unless(boundp('flSummaryBox) flSummaryBox=nil)
unless(boundp('flSummarySerial) flSummarySerial=0)
unless(boundp('flSummaryOpen) flSummaryOpen=nil)
unless(boundp('flModeBox) flModeBox=nil)
unless(boundp('flModeSerial) flModeSerial=0)
unless(boundp('flModeOpen) flModeOpen=nil)

; Block cells (schematic made of sub-cells), cached per load.
flBlockCellCache=makeTable('flBlockCellCache nil)
; Longest schematic name variants of layout cells, cached per search.
flVariantCache=makeTable('flVariantCache nil)
; Unit cell of each saved layout block (bundle), or 'none. Set at capture.
flLayCellUnits=makeTable('flLayCellUnits nil)

flVersion="3.69"
flBottomMode=nil
flSchTargets=nil
flLayTargets=nil
flSourceCell=nil
flSourceLib=nil
flLaySourceCell=nil
flLayCellTargets=nil
flLastReport=nil

flAutoZoom=t
; L2S: also select what is found in the opened schematic cell (instance,
; or the wires of a net). nil: probe only.
flL2SSelect=t
; t: print every trace line (BLOCK, REQUIRED, DESCEND, counters).
flVerbose=nil
flShowWarningPopup=t
flDetailLimit=20
flWarningLimit=20
flPopupLines=5
flMaxDepth=64
flMaxVisits=100000
flDonutOuter=0.8
flDonutInner=0.4
; Half size of the candidate box + X (terminal candidates).
flCandidateHalf=0.4
flSchViewName="schematic"
flFindMissingByPins=t
flTraverseMosaics=t
flPinDescendLimit=4
; CURRENT: a block endpoint whose block is placed directly in the edit
; cell with the pin label at its top level is marked there (t), instead of
; being skipped with "use CURRENT TO BOTTOM" (nil).
flCurrentBlockPins=t
; Schematic levels followed below an unlabeled block endpoint (BOTTOM mode).
flSchDescendLimit=6
; Summary window closes by itself after this many seconds (0 = stays open).
flSummaryCloseSeconds=5
; Mode popup (Keypad 2) closes by itself after this many seconds
; (0 = no popup, CIW line only).
flModeCloseSeconds=1
; Time limit in seconds (0 = none). The pin guide (S2L) or the schematic
; walk and trace (L2S) stops here and the marks found so far stay; the whole
; search stops at twice this time.
flTimeoutSeconds=8
; Block schematic -> layout cell: same cell name first (t), then labels.
flUseCellNameMatch=t
; Share of a block schematic's instance names that must be labels in the
; layout cell (0..1).
flBlockMatchMin=0.5
; Instance target without an instance-name label: select the layout
; instance of the same cell (blocks: also "<cell>_<suffix>", e.g.
; blk_gen_temp); the CIW shows its Library, Cell and Name.
flSelectCellByName=t
; L2S: also probe nets passed through these cells (e.g. BUSA<0> =
; IBUSB<2> through netcon).
; Entry "cell": any terminal to any other terminal (2-terminal cells).
; Entry list("cell" "A" "B"): only terminal A <-> terminal B; the others
; are not followed (wire_couple: N1 <-> N2; B is the coupled neighbor).
flFollowNetcons=t
flNetconCells=list(
    "netcon"
    list("wire_couple" "N1" "N2")
    list("wire_model" "N1" "N2")
)
; Cells whose name starts with one of these are pass-through cells too
; (wire_model2, ...): N1 <-> N2 when the cell has both, else its two
; terminals when it has exactly two; otherwise not followed.
flNetconPrefixes=list("wire_")
; L2S CURRENT TO BOTTOM: follow the net into block cells by pin bit
; (flTraceDown) and up to the parent cell when the schematic was entered by
; descend (flTraceUpLevels levels). At most flTraceMaxNets extra nets.
flTraceDown=t
flTraceUpLevels=2
flTraceMaxNets=50
; L2S: label whose net is not in the schematic of its layout cell: at most
; this many schematic cells that have the net are named in the CIW.
flHintMax=3

flIdentityLabelLayers=list("ITXT" "M1TXT")
flTerminalLabelLayers=list("ITXT" "M1TXT")
; Pin labels are also read on every layer whose name ends with this text
; (M2TXT, M3TXT, TMTXT, ...). nil = only flTerminalLabelLayers.
flTerminalLabelSuffix="TXT"

; Labels inside PCell masters are terminal texts (D, S, G), not net or
; instance names: skip them in name searches. They are still read for
; terminal positions.
flSkipPCellLabels=t

; Terminal pairs that may be swapped in layout (MOS source/drain). On a
; PCell instance both terminals of a pair are boxed as candidates.
; Set to nil to mark only the schematic terminal.
flSwapPins=list(list("D" "S"))

; Geometry terminals for cells that carry no pin labels.
; Edit this block for another process or project.
flUseGeometryTerminals=t
; Option marker layer and the metal layer that makes the option ON.
flOptionLayers=list(
    list("M1RES" "MET1")
    list("M2RES" "MET2")
    list("M3RES" "MET3")
)
; Resistor body layer, and the master-level cell that forms a resistor end.
flResistorLayers=list("P1RES")
flResistorEndCells=list("cont")
; Masters with more instances than this are treated as ordinary blocks.
flGeometryMaxInstances=6
; Schematic property read for the option state (SPICE style value):
; at or below flOptionOnMaxOhm is ON, at or above flOptionOffMinOhm is OFF.
flOptionProp="r"
flOptionOnMaxOhm=1.0
flOptionOffMinOhm=1.0e6
flSchInstances=nil

flProbeOrder=nil
flProbeLPPs=list(
    list("y0" "drawing") list("y1" "drawing")
    list("y2" "drawing") list("y3" "drawing")
    list("y4" "drawing") list("y5" "drawing")
    list("y6" "drawing") list("y7" "drawing")
    list("y8" "drawing") list("y9" "drawing")
)

; Highlight colors are used in this order, by the display color name of
; each highlight layer (y0..y9): the first color of each group, then all
; the other colors (a second pink, ...).
; flShowColors() lists the layers, their colors and the order used.
; Inside a group the names are tried in this order (dark pink first).
flColorOrder=list(
    list("magenta" "fuchsia" "deeppink" "hotpink" "pink" "rose")
    list("orange")
    list("yellow" "gold")
    list("green" "lime")
    list("blue" "cyan" "navy" "sky")
    list("purple" "violet" "lavender" "plum")
    list("white")
)
; Optional: this layer first anyway, e.g. list("y5" "drawing").
flFirstLPP=nil

procedure(flModeName()
    if(flBottomMode then "CURRENT TO BOTTOM" else "CURRENT")
)

; "A, B, C, +5 more"
procedure(flNameListText(names)
    prog((text count)
        text=""
        count=0

        foreach(n names
            when(count<6
                text=strcat(text if(count>0 then ", " else "") n)
            )
            count=count+1
        )

        when(count>6
            text=strcat(text sprintf(nil ", +%d more" count-6))
        )

        return(text)
    )
)

; Trace line: kept for flPrintLastReport(), printed only with flVerbose.
procedure(flDetail(message)
    flDetails=cons(message flDetails)

    when(flVerbose
        if(flDetailCount<flDetailLimit then
            printf("%s\n" message)
            flDetailCount=flDetailCount+1
        else
            flDetailOmitted=flDetailOmitted+1
        )
    )
)

; Verbose-only message outside a search.
procedure(flTrace(message)
    when(flVerbose printf("%s\n" message))
    t
)

; Target-level problem: counted, saved, shown in the popup.
procedure(flWarn(message)
    flWarnings=cons(message flWarnings)
    flWarningCount=flWarningCount+1
    when(flWarningCount<=flWarningLimit
        printf("%s\n" message)
    )
    flPartial=t
)

; Problem the marks cannot show: also opens the summary window.
procedure(flAlert(message)
    flWarn(message)
    flAlerts=cons(message flAlerts)
    flAlertCount=flAlertCount+1
    t
)

; Target not found: opens the summary window only when nothing at all
; was marked in this search (e.g. a lone terminator instance).
procedure(flSoftAlert(message)
    flWarn(message)
    flSoftAlerts=cons(message flSoftAlerts)
    flSoftCount=flSoftCount+1
    t
)

; Traversal-level information: CIW and report only, no popup by itself.
; quiet=t: kept for the report, printed only with flVerbose.
procedure(flNote(message @optional quiet)
    unless(member(message flNotes)
        flNotes=cons(message flNotes)

        when(!quiet || flVerbose
            printf("%s\n" message)
        )
    )
    t
)

procedure(flPrintLastReport()
    foreach(message flLastReport
        printf("%s\n" message)
    )
    t
)

procedure(flExpand(name)
    prog((r names)
        unless(stringp(name) && strlen(name)>0
            return(nil)
        )
        r=errset(dbProduceMemName(name) nil)
        unless(r && listp(car(r)) && car(r)
            return(nil)
        )
        names=car(r)
        foreach(n names
            unless(stringp(n) && strlen(n)>0
                return(nil)
            )
        )
        return(names)
    )
)

procedure(flContains(expression name)
    expression==name || member(name flExpand(expression))
)

procedure(flName(obj)
    prog((r)
        r=errset(obj~>name nil)
        return(if(r && stringp(car(r)) then car(r) else nil))
    )
)

procedure(flNetName(obj)
    prog((r)
        r=errset(obj~>net~>name nil)
        return(if(r && stringp(car(r)) then car(r) else nil))
    )
)

procedure(flPinSymbolP(obj)
    prog((r)
        r=errset(obj~>master~>cellName nil)
        return(r && member(car(r) list("ipin" "opin" "iopin")))
    )
)

procedure(flText(obj)
    prog((r a)
        when(obj~>objType=="label"
            return(obj~>theLabel)
        )
        when(obj~>objType=="textDisplay"
            r=errset(obj~>associate nil)
            when(r
                a=car(r)
                return(flName(a) || flNetName(a))
            )
        )
        return(nil)
    )
)

procedure(flTarget(obj)
    prog((name r pin a)
        when(obj~>objType=="inst"
            unless(flPinSymbolP(obj)
                return(list('inst obj~>name obj))
            )

            r=errset(obj~>pin nil)
            when(r pin=car(r))
            name=flNetName(pin) || flNetName(obj) || flName(pin)

            when(name return(list('port name)))
            return(nil)
        )

        when(obj~>objType=="textDisplay"
            r=errset(obj~>associate nil)
            when(r && car(r)
                a=car(r)
                when(a~>objType=="inst"
                    return(flTarget(a))
                )
            )
        )

        name=flNetName(obj)
        when(name return(list('net name)))

        name=flText(obj)
        when(name return(list('text name)))

        when(obj~>objType=="term"
            return(list('port obj~>name))
        )

        when(obj~>objType=="pin"
            r=errset(obj~>term~>name nil)
            when(r && stringp(car(r))
                return(list('port car(r)))
            )
        )

        return(nil)
    )
)

; Return (scalar-instance/pin-pairs error-message).
procedure(flEndpointInfo(cv name @optional (remember t))
    prog((r sig records it pos width im pm pairs)
        r=errset(dbFindSigByName(cv name) nil)
        unless(r && car(r)
            return(list(nil "No exact schematic signal"))
        )

        sig=car(r)
        r=errset(sig~>memInstTerms nil)
        unless(r
            return(list(nil "Cannot read schematic terminals"))
        )

        records=car(r)

        foreach(rec records
            unless(listp(rec) && length(rec)>=2
                return(list(nil "Unsupported terminal record"))
            )

            it=car(rec)
            pos=cadr(rec)

            unless(it && numberp(pos) && pos>=0
                return(list(nil "Invalid terminal member position"))
            )

            r=errset(dbGetNameNumBit(it~>name) nil)
            unless(r && numberp(car(r)) && car(r)>0
                return(list(nil "Cannot resolve terminal width"))
            )

            width=car(r)

            r=errset(
                dbGetMemName(it~>inst~>name fix(pos/width))
                nil
            )
            unless(r && stringp(car(r))
                return(list(nil "Cannot resolve scalar instance"))
            )
            im=car(r)

            r=errset(
                dbGetMemName(it~>name mod(pos width))
                nil
            )
            unless(r && stringp(car(r))
                return(list(nil "Cannot resolve scalar pin"))
            )
            pm=car(r)

            unless(member(list(im pm) pairs)
                pairs=cons(list(im pm) pairs)
            )

            when(remember
                flRememberInstance(it~>inst im)
            )
        )

        return(list(reverse(pairs) nil))
    )
)

; Edit-cell instance that owns a figure selected through an instance.
procedure(flPathOwner(cv fig path)
    prog((all found r cand master owners)
        all=cv~>instances

        foreach(step path
            cand=if(listp(step) then car(step) else step)
            r=errset(cand~>objType nil)

            when(r && car(r)=="inst" && member(cand all)
                unless(member(cand found)
                    found=cons(cand found)
                )
            )
        )

        when(length(found)==1
            return(car(found))
        )

        r=errset(fig~>cellView nil)
        master=if(r then car(r) else nil)

        foreach(inst found
            when(master && inst~>master==master
                owners=cons(inst owners)
            )
        )

        return(if(length(owners)==1 then car(owners) else nil))
    )
)

; Terminal name of a selected symbol pin figure, or of its pin label.
procedure(flFigPinName(fig)
    prog((r)
        r=errset(fig~>pin~>term~>name nil)
        when(r && stringp(car(r)) return(car(r)))

        r=errset(fig~>term~>name nil)
        when(r && stringp(car(r)) return(car(r)))

        r=errset(fig~>pin~>name nil)
        when(r && stringp(car(r)) return(car(r)))

        r=errset(
            if(fig~>objType=="label" then fig~>theLabel else nil)
            nil
        )
        when(r && stringp(car(r)) return(car(r)))

        return(nil)
    )
)

; External net on inst/pinName. The instTerm name is the terminal name.
procedure(flInstPinNet(inst pinName)
    prog((name)
        foreach(it inst~>instTerms
            when(!name && it~>name==pinName
                name=flNetName(it)
            )
        )
        return(name)
    )
)

; Instance pins selected in the schematic (the red squares).
; They are not in geGetSelSet(); geGetObjectSelectedSet() returns
; entries shaped like (pinFigure ((instance 0 0 0))).
; Do not use the internal symbol terminal name as the external net name.
; Return (targets ownerInstanceNames entryCount).
procedure(flSelectedPinTargets(cv)
    prog((r recs targets owners fig path type inst pinName name)
        r=errset(geGetObjectSelectedSet(hiGetCurrentWindow()) nil)

        unless(r && car(r)
            r=errset(geGetObjectSelectedSet() nil)
        )

        recs=if(r && listp(car(r)) then car(r) else nil)

        foreach(rec recs
            fig=if(listp(rec) then car(rec) else rec)
            path=if(listp(rec) then cadr(rec) else nil)
            unless(listp(path) path=list(path))

            r=errset(fig~>objType nil)
            type=if(r then car(r) else nil)
            inst=nil
            pinName=nil
            name=nil

            if(type=="instTerm" then
                r=errset(fig~>inst nil)
                inst=if(r then car(r) else nil)
                pinName=flName(fig)
                name=flNetName(fig)
            else
                when(path
                    inst=flPathOwner(cv fig path)
                    pinName=flFigPinName(fig)

                    when(inst && pinName
                        name=flInstPinNet(inst pinName)
                    )
                )
            )

            cond(
                (name
                    unless(member(list('net name) targets)
                        targets=cons(list('net name) targets)
                    )

                    when(inst && !member(flName(inst) owners)
                        owners=cons(flName(inst) owners)
                    )

                    flTrace(sprintf(nil
                        "[S2L] PIN %L/%L -> net=%L"
                        flName(inst) pinName name
                    ))
                )

                (path || type=="instTerm"
                    flTrace(sprintf(nil
                        "[S2L] PIN-SELECT unresolved: type=%L cell=%L pin=%L owner=%L path=%L"
                        type
                        car(errset(fig~>cellView~>cellName nil))
                        pinName
                        flName(inst)
                        path
                    ))
                )
            )
        )

        return(list(reverse(targets) owners length(recs)))
    )
)

; Block cell: its schematic holds sub-cells that have their own schematic
; (blk_gen made of flip-flops), not only primitive devices (a standard
; cell made of transistors). Cached per load.
procedure(flBlockCellP(lib cell)
    prog((key cached r cv found)
        unless(stringp(lib) && stringp(cell) return(nil))

        key=strcat(lib "/" cell)
        cached=flBlockCellCache[key]
        when(cached return(cached=='yes))

        when(ddGetObj(lib cell flSchViewName)
            r=errset(dbOpenCellViewByType(lib cell flSchViewName "" "r") nil)
            cv=if(r then car(r) else nil)

            when(cv
                foreach(inst cv~>instances
                    when(
                        !found &&
                        !flPinSymbolP(inst) &&
                        ddGetObj(inst~>libName inst~>cellName flSchViewName)

                        found=t
                    )
                )
            )
        )

        flBlockCellCache[key]=if(found then 'yes else 'no)
        return(found)
    )
)

; (cellName isBlock) of a selected schematic instance.
procedure(flInstCellInfo(inst)
    prog((r lib cell)
        r=errset(list(inst~>libName inst~>cellName) nil)
        unless(r return(nil))

        lib=car(car(r))
        cell=cadr(car(r))
        unless(stringp(cell) return(nil))

        return(list(cell car(errset(flBlockCellP(lib cell) nil))))
    )
)

procedure(flCaptureSch(cv)
    prog((sel pinInfo target seen info raw cell)
        flSchTargets=nil
        flSchInstances=nil
        flSourceCell=cv~>cellName
        flSourceLib=cv~>libName

        sel=geGetSelSet()
        pinInfo=flSelectedPinTargets(cv)

        foreach(obj sel
            target=flTarget(obj)

            when(target
                if(
                    car(target)=='inst &&
                    member(cadr(target) cadr(pinInfo))
                then
                    flTrace(sprintf(nil
                        "[S2L] Instance %L replaced by its selected pin."
                        cadr(target)
                    ))
                else
                    raw=cons(target raw)
                )
            )
        )

        raw=append(
            reverse(raw)
            car(pinInfo)
        )

        foreach(target raw
            foreach(name flExpand(cadr(target))
                unless(member(list(car(target) name) seen)
                    seen=cons(list(car(target) name) seen)
                    info=list(nil nil)
                    cell=nil

                    if(car(target)=='inst then
                        when(caddr(target)
                            cell=flInstCellInfo(caddr(target))
                        )
                    else
                        info=flEndpointInfo(cv name)
                    )

                    ; (kind name pairs reason cellInfo)
                    flSchTargets=cons(
                        list(
                            car(target)
                            name
                            car(info)
                            cadr(info)
                            cell
                        )
                        flSchTargets
                    )
                )
            )
        )

        flSchTargets=reverse(flSchTargets)

        when(flSchTargets
            printf(
                "[S2L] mode=%s; saved %s\n"
                flModeName()
                flNameListText(mapcar('cadr flSchTargets))
            )
        )

        foreach(rec flSchTargets
            flTrace(sprintf(nil
                "[S2L] TARGET kind=%L name=%L endpoints=%L"
                car(rec) cadr(rec) caddr(rec)
            ))
        )

        unless(flSchTargets
            printf(
                "[S2L] Nothing saved. Select a wire, net label, instance, or instance pin.\n"
            )
            flTrace(sprintf(nil
                "[S2L] Selection debug: selSet=%L objectSelSet=%d"
                sel~>objType
                caddr(pinInfo)
            ))
        )

        return(flSchTargets!=nil)
    )
)

procedure(flCaptureLay()
    prog((r cell unit)
        flLayTargets=nil
        flLaySourceCell=nil
        flLayCellTargets=nil
        flLayCellUnits=makeTable('flLayCellUnits nil)

        foreach(obj geGetSelSet()
            ; Instance or mosaic (a block): saved by its cell name.
            when(member(obj~>objType list("inst" "mosaic"))
                cell=flFigCellName(obj)

                when(stringp(cell) && !member(cell flLayCellTargets)
                    flLayCellTargets=cons(cell flLayCellTargets)

                    ; Bundle of one cell: that cell is searched by name.
                    unit=car(errset(flLayoutUnit(flFigMaster(obj)) nil))
                    flLayCellUnits[cell]=if(stringp(unit) then unit else 'none)

                    when(stringp(unit)
                        printf(
                            "[L2S] cell %s = bundle of %s\n"
                            cell unit
                        )
                    )
                )
            )

            when(obj~>objType=="label"
                ; Layout cell that holds the label (blk_gen, blk_grp, ...).
                unless(flLaySourceCell
                    r=errset(obj~>cellView~>cellName nil)
                    flLaySourceCell=if(r then car(r) else nil)
                )

                foreach(name flExpand(obj~>theLabel)
                    unless(member(name flLayTargets)
                        flLayTargets=cons(name flLayTargets)
                    )
                )
            )
        )

        flLayTargets=reverse(flLayTargets)
        flLayCellTargets=reverse(flLayCellTargets)

        if(flLayTargets || flLayCellTargets then
            printf(
                "[L2S] mode=%s; saved %s\n"
                flModeName()
                flNameListText(
                    append(
                        flLayTargets
                        mapcar(
                            lambda((c) strcat("cell " c))
                            flLayCellTargets
                        )
                    )
                )
            )
        else
            printf("[L2S] Nothing saved. Select layout labels or instances.\n")
        )

        return(flLayTargets || flLayCellTargets)
    )
)

; Cell name of a layout instance or mosaic, or nil.
procedure(flFigCellName(fig)
    prog((info r)
        when(fig~>objType=="inst"
            return(car(errset(fig~>cellName nil)))
        )

        info=flMosaicInfo(fig)
        when(info
            return(car(errset(car(info)~>cellName nil)))
        )

        r=errset(car(fig~>instanceList)~>cellName nil)
        return(if(r then car(r) else nil))
    )
)

; Layout master of an instance or mosaic.
procedure(flFigMaster(fig)
    prog((info r)
        when(fig~>objType=="inst"
            return(car(errset(fig~>master nil)))
        )

        info=flMosaicInfo(fig)
        when(info
            return(car(info))
        )

        r=errset(car(fig~>instanceList)~>master nil)
        return(if(r then car(r) else nil))
    )
)

; Unit cell of a layout block (bundle): every sub-instance (PCells such as
; contacts aside) and every mosaic is of one cell X, and the block name
; holds X at its start or end (a_blk_ecc_x2 holds a_blk_ecc, bitcellx2
; holds bitcell). Otherwise nil.
procedure(flLayoutUnit(master)
    prog((layCell unit cell bad n m r)
        unless(master return(nil))

        layCell=car(errset(master~>cellName nil))
        unless(stringp(layCell) return(nil))

        r=errset(master~>instances nil)

        foreach(inst if(r then car(r) else nil)
            when(and(!bad inst~>objType=="inst")
                unless(flPCellP(car(errset(inst~>master nil)))
                    cell=car(errset(inst~>cellName nil))

                    if(!unit then
                        unit=cell
                    else
                        unless(cell==unit bad=t)
                    )
                )
            )
        )

        r=errset(master~>mosaics nil)

        foreach(mo if(r then car(r) else nil)
            unless(bad
                cell=flFigCellName(mo)

                if(!unit then
                    unit=cell
                else
                    unless(cell==unit bad=t)
                )
            )
        )

        when(bad || !stringp(unit) return(nil))

        n=strlen(unit)
        m=strlen(layCell)
        unless(m>n return(nil))

        unless(
            or(
                substring(layCell 1 n)==unit
                substring(layCell m-n+1 n)==unit
            )

            return(nil)
        )

        return(unit)
    )
)

; Lengths of the longest front and back name variants of layout cell
; layCell that are schematic cells in lib: list(front back), 0 for none.
; Front variants of a_blk_ecc_x2: a, a_blk, a_blk_ecc; back variants:
; blk_ecc_x2, ecc_x2, x2. Cached per search.
procedure(flVariantLengths(layCell lib)
    prog((key cached m front back part)
        key=strcat(lib "/" layCell)
        cached=flVariantCache[key]
        when(cached return(cached))

        m=strlen(layCell)
        front=0
        back=0

        for(i 2 m-1
            when(substring(layCell i 1)=="_"
                part=substring(layCell 1 i-1)
                when(and(
                        strlen(part)>front
                        car(errset(ddGetObj(lib part "schematic") nil))
                    )
                    front=strlen(part)
                )

                part=substring(layCell i+1 m-i)
                when(and(
                        strlen(part)>back
                        car(errset(ddGetObj(lib part "schematic") nil))
                    )
                    back=strlen(part)
                )
            )
        )

        cached=list(front back)
        flVariantCache[key]=cached
        return(cached)
    )
)

; Schematic cell `cell` (library lib) is layout cell layCell: same name,
; or the longest name variant (cell_xxx or xxx_cell) that is a schematic
; cell in lib. A shorter variant is another cell: layout a_blk_ecc_x2 is
; a_blk_ecc, not a_blk. Without lib any variant counts.
procedure(flCellVariantP(cell layCell @optional lib)
    prog((n m lengths)
        unless(stringp(cell) && stringp(layCell) return(nil))
        when(cell==layCell return(t))

        n=strlen(cell)
        m=strlen(layCell)
        unless(m>n+1 return(nil))

        lengths=if(stringp(lib) then
            flVariantLengths(layCell lib)
        else
            list(0 0)
        )

        when(and(
                substring(layCell 1 n+1)==strcat(cell "_")
                n>=car(lengths)
            )
            return(t)
        )

        when(and(
                substring(layCell m-n n+1)==strcat("_" cell)
                n>=cadr(lengths)
            )
            return(t)
        )

        return(nil)
    )
)

; Schematic instance inst is of layout cell layCell: same cell name; for a
; bundle (flLayoutUnit) its unit cell only; else for a block the longest
; name variant (blk_gen <- blk_gen_xxx, xxx_blk_gen; not blk <-
; blk_gen_xxx when blk_gen exists).
procedure(flSchCellMatch(inst layCell)
    prog((cell unit)
        cell=inst~>cellName
        unless(stringp(cell) && stringp(layCell) return(nil))
        when(cell==layCell return(t))

        ; Bundle: the layout block is copies of one cell; only that cell.
        unit=flLayCellUnits[layCell]
        when(stringp(unit)
            return(cell==unit)
        )

        unless(flCellVariantP(cell layCell inst~>libName)
            return(nil)
        )

        return(car(errset(flBlockCellP(inst~>libName cell) nil)))
    )
)

; Some instance of a saved layout cell is at or below schematic cv.
procedure(flCellsBelow(cv stack)
    prog((key state found child)
        key=strcat(cv~>libName "/" cv~>cellName)
        state=flCellsBelowTable[key]

        when(state=='yes return(t))
        when(state return(nil))
        when(member(key stack) return(nil))
        when(flSoftTimeUp() return(nil))

        flCellsBelowTable[key]='pending

        foreach(inst cv~>instances
            when(!found && inst~>objType=="inst" && !flPinSymbolP(inst)
                foreach(cell flLayCellTargets
                    when(flSchCellMatch(inst cell) found=t)
                )

                unless(found
                    child=car(errset(flChildSchematic(inst) nil))

                    when(child && child!=cv && flCellsBelow(child cons(key stack))
                        found=t
                    )
                )
            )
        )

        flCellsBelowTable[key]=if(found then 'yes else 'no)
        return(found)
    )
)

; Layout cell targets in schematic cv: instances of the cell are selected
; in the searched cell (depth 0) and probed below it (BOTTOM).
procedure(flWalkCells(cv path ownerBBox depth stack win)
    prog((key index hit child)
        when(flSoftTimeUp() return(nil))

        when(flVisits>=flMaxVisits || depth>flMaxDepth
            flTraversalLimited=t
            return(nil)
        )

        key=list(cv~>libName cv~>cellName cv~>viewName)

        when(member(key stack)
            flTraversalLimited=t
            return(nil)
        )

        flVisits=flVisits+1

        foreach(inst cv~>instances
            when(inst~>objType=="inst" && !flPinSymbolP(inst)
                hit=nil
                index=length(flLayTargets)

                foreach(cell flLayCellTargets
                    when(!hit && flSchCellMatch(inst cell)
                        hit=t
                        flMarkFound(strcat("cell " cell))

                        if(depth==0 then
                            unless(member(inst flCellSelected)
                                flCellSelected=cons(inst flCellSelected)
                            )

                            flCellSelects=flCellSelects+1
                            flResultBBox=flUnion(flResultBBox inst~>bBox)

                            flNote(sprintf(nil
                                "[L2S] cell %s: selected %s (%s)"
                                cell inst~>name inst~>cellName
                            ))
                        else
                            when(flProbe(win flJoin(path inst~>name) nil index)
                                flResultBBox=flUnion(
                                    flResultBBox
                                    ownerBBox || inst~>bBox
                                )
                            )

                            flNote(sprintf(nil
                                "[L2S] cell %s: probed %s (%s)"
                                cell flJoin(path inst~>name) inst~>cellName
                            ))
                        )
                    )

                    index=index+1
                )

                ; BOTTOM: go down only where a saved cell is below (not
                ; into a found block itself).
                when(flBottomMode && !hit
                    child=car(errset(flChildSchematic(inst) nil))

                    when(child && child!=cv && flCellsBelow(child cons(key stack))
                        foreach(memberName flExpand(inst~>name)
                            flWalkCells(
                                child
                                flJoin(path memberName)
                                ownerBBox || inst~>bBox
                                depth+1
                                cons(key stack)
                                win
                            )
                        )
                    )
                )
            )
        )

        return(t)
    )
)

procedure(flUnion(a b)
    cond(
        (!a b)
        (!b a)
        (t
            list(
                list(
                    min(caar(a) caar(b))
                    min(cadar(a) cadar(b))
                )
                list(
                    max(caadr(a) caadr(b))
                    max(cadadr(a) cadadr(b))
                )
            )
        )
    )
)

procedure(flCenter(bb)
    list(
        (caar(bb)+caadr(bb))/2.0
        (cadar(bb)+cadadr(bb))/2.0
    )
)

procedure(flInside(p bb)
    bb && car(p)>=caar(bb) && car(p)<=caadr(bb) &&
    cadr(p)>=cadar(bb) && cadr(p)<=cadadr(bb)
)

procedure(flJoin(path name)
    if(path=="/" || path=="" then
        strcat("/" name)
    else
        strcat(path "/" name)
    )
)

; True when the figure's cellview is shown in a window (a figure of a
; closed window cannot be deselected and only causes a GE warning).
procedure(flFigShown(fig)
    prog((r cv)
        r=errset(fig~>cellView nil)
        cv=if(r then car(r) else nil)
        unless(cv return(nil))

        r=errset(geGetCellViewWindow(cv) nil)
        ; Function not available: try to deselect as before.
        unless(r return(t))
        return(car(r)!=nil)
    )
)

procedure(flClearOwned(direction)
    prog((keep)
        foreach(rec flHilightRecords
            if(!direction || car(rec)==direction then
                errset(
                    when(geIsValidHilightSet(cadr(rec))
                        geDeleteHilightSet(cadr(rec))
                    )
                    nil
                )
            else
                keep=cons(rec keep)
            )
        )

        flHilightRecords=reverse(keep)
        keep=nil

        foreach(rec flProbeRecords
            if(!direction || car(rec)==direction then
                errset(
                    geDeleteProbe(cadr(rec) caddr(rec))
                    nil
                )
            else
                keep=cons(rec keep)
            )
        )

        flProbeRecords=reverse(keep)
        keep=nil

        foreach(rec flSelectionRecords
            if(!direction || car(rec)==direction then
                when(flFigShown(cadr(rec))
                    errset(geDeselectFig(cadr(rec)) nil)
                )
            else
                keep=cons(rec keep)
            )
        )

        flSelectionRecords=reverse(keep)
        return(t)
    )
)

procedure(flSelect(fig)
    if(fig~>objType=="label" then
        flSelLabelCount=flSelLabelCount+1
    else
        flSelInstCount=flSelInstCount+1
    )

    unless(geIsFigSelected(fig)
        geSelectFig(fig)
        flSelectionRecords=cons(
            list('S2L fig)
            flSelectionRecords
        )
    )
)

; CIW: each highlight layer, its display color and the order used.
; Usage: flShowColors()
procedure(flShowColors()
    prog((cv tf r lp packet)
        cv=geGetEditCellView()
        tf=if(cv then techGetTechFile(cv) else nil)
        unless(tf
            printf("[FINDER] Open a layout first.\n")
            return(nil)
        )

        foreach(lpp flProbeLPPs
            r=errset(techGetLP(tf lpp) nil)
            lp=if(r then car(r) else nil)
            packet=nil

            when(lp
                r=errset(drGetPacket("display" techGetLPPacketName(lp)) nil)
                packet=if(r then car(r) else nil)
            )

            printf("[FINDER] %L color=%L\n" lpp if(packet then nth(5 packet) else "?"))
        )

        printf("[FINDER] order used: %L\n" flPalette(cv))
        return(t)
    )
)

procedure(flPalette(cv)
    prog((tf out used r lp packet color colors sorted hit)
        tf=techGetTechFile(cv)
        unless(tf return(nil))

        foreach(lpp flProbeLPPs
            r=errset(techGetLP(tf lpp) nil)

            when(r && car(r)
                lp=car(r)

                r=errset(
                    drGetPacket("display" techGetLPPacketName(lp))
                    nil
                )

                when(r && car(r)
                    packet=car(r)
                    color=nth(5 packet)

                    unless(member(color used)
                        used=cons(color used)
                        out=cons(lpp out)
                        colors=cons(list(lpp color) colors)
                    )
                )
            )
        )

        ; Order by color: one pink, one orange, one yellow, one green, one
        ; blue, one purple, one white, then the rest (a second pink etc.).
        colors=reverse(colors)
        sorted=nil

        foreach(group flColorOrder
            hit=nil

            ; Names in the listed order: magenta before pink.
            foreach(want group
                foreach(rec colors
                    when(
                        !hit &&
                        !member(car(rec) sorted) &&
                        stringp(cadr(rec)) &&
                        rexMatchp(want lowerCase(cadr(rec)))

                        hit=t
                        sorted=append(sorted list(car(rec)))
                    )
                )
            )
        )

        foreach(rec colors
            unless(member(car(rec) sorted)
                sorted=append(sorted list(car(rec)))
            )
        )

        when(flFirstLPP && member(flFirstLPP sorted)
            sorted=cons(flFirstLPP remove(flFirstLPP sorted))
        )

        flDetail(sprintf(nil "[FINDER] highlight order %L" sorted))
        return(sorted)
    )
)

procedure(flHilight(cv lpp direction)
    prog((hs)
        hs=geCreateHilightSet(cv lpp nil)

        when(hs
            hs~>enable=t
            flHilightRecords=cons(
                list(direction hs)
                flHilightRecords
            )
        )

        return(hs)
    )
)

; S2L results are calculated in edit-cell coordinates.
; Convert only when displaying them in the window cellview.
procedure(flDisplayPoint(point)
    if(flEIP then
        geEditToWindowPoint(flSearchWindow point)
    else
        point
    )
)

procedure(flDisplayBBox(bb)
    prog((out p)
        unless(bb return(nil))

        foreach(corner
            list(
                car(bb)
                cadr(bb)
                list(caar(bb) cadadr(bb))
                list(caadr(bb) cadar(bb))
            )

            p=flDisplayPoint(corner)
            out=flUnion(out list(p p))
        )

        return(out)
    )
)

; Confirmed location: donut + guide line.
procedure(flMark(hs point bb)
    prog((p origin)
        p=flDisplayPoint(point)
        origin=flDisplayPoint(0:0)

        geAddHilightDonut(
            hs p flDonutOuter*flMarkScale flDonutInner
        )
        geAddHilightLine(hs list(origin p))

        flResultBBox=flUnion(
            flResultBBox
            flDisplayBBox(bb)
        )

        flMatches=flMatches+1
        return(t)
    )
)

; Candidate location: box + X + guide line, same color as the target.
procedure(flMarkCandidate(hs point)
    prog((p origin s x y)
        p=flDisplayPoint(point)
        origin=flDisplayPoint(0:0)
        s=flCandidateHalf*flMarkScale
        x=car(p)
        y=cadr(p)

        geAddHilightLine(hs list(list(x-s y-s) list(x+s y-s)))
        geAddHilightLine(hs list(list(x+s y-s) list(x+s y+s)))
        geAddHilightLine(hs list(list(x+s y+s) list(x-s y+s)))
        geAddHilightLine(hs list(list(x-s y+s) list(x-s y-s)))
        geAddHilightLine(hs list(list(x-s y-s) list(x+s y+s)))
        geAddHilightLine(hs list(list(x-s y+s) list(x+s y-s)))
        geAddHilightLine(hs list(origin p))

        flResultBBox=flUnion(
            flResultBBox
            flDisplayBBox(list(point point))
        )

        flMatches=flMatches+1
        return(t)
    )
)

procedure(flZoom(win)
    prog((bb mx my)
        unless(flAutoZoom && flResultBBox return(nil))

        bb=flResultBBox
        mx=max(flDonutOuter 2.0 (caadr(bb)-caar(bb))*0.20)
        my=max(flDonutOuter 2.0 (cadadr(bb)-cadar(bb))*0.20)

        hiUpdate()

        errset(
            hiZoomIn(
                win
                list(
                    list(caar(bb)-mx cadar(bb)-my)
                    list(caadr(bb)+mx cadadr(bb)+my)
                )
            )
            nil
        )

        return(t)
    )
)

; Return (allLabels identityLabels) for one layout cellview, cached per run.
; True when master is a PCell (submaster or super master).
procedure(flPCellP(master)
    prog((r)
        unless(master return(nil))

        r=errset(master~>superMaster nil)
        when(r && car(r) return(t))

        r=errset(master~>isParamCell nil)
        when(r && car(r) return(t))

        return(nil)
    )
)

procedure(flLayoutIndex(cv)
    prog((cached labels identities)
        cached=flIndexTable[cv]
        when(cached return(cached))

        ; PCell texts (D, S, G) are terminal markers, not names.
        when(flSkipPCellLabels && flPCellP(cv)
            cached=list(nil nil)
            flIndexTable[cv]=cached
            return(cached)
        )

        foreach(fig cv~>shapes
            when(fig~>objType=="label"
                labels=cons(fig labels)

                when(member(fig~>layerName flIdentityLabelLayers)
                    identities=cons(fig identities)
                )
            )
        )

        cached=list(labels identities)
        flIndexTable[cv]=cached
        return(cached)
    )
)

; Return (master xy orient rows columns uX uY name) for a simple mosaic,
; or nil when the mosaic cannot be expanded safely.
procedure(flMosaicInfo(m)
    prog((r type il master orient vals name)
        r=errset(m~>mosaicType nil)
        type=if(r then car(r) else nil)
        when(stringp(type) && type!="simple"
            return(nil)
        )

        r=errset(m~>instanceList nil)
        il=if(r then car(r) else nil)
        when(listp(il) && length(il)>1
            return(nil)
        )

        r=errset(m~>master nil)
        master=if(r then car(r) else nil)
        when(!master && il
            r=errset(car(il)~>master nil)
            master=if(r then car(r) else nil)
        )

        r=errset(m~>orient nil)
        orient=if(r then car(r) else nil)
        when(!stringp(orient) && il
            r=errset(car(il)~>orient nil)
            orient=if(r then car(r) else nil)
        )
        unless(stringp(orient) orient="R0")

        r=errset(list(m~>xy m~>rows m~>columns m~>uX m~>uY) nil)
        unless(r return(nil))
        vals=car(r)

        unless(
            master &&
            listp(nth(0 vals)) &&
            fixp(nth(1 vals)) && nth(1 vals)>0 &&
            fixp(nth(2 vals)) && nth(2 vals)>0 &&
            numberp(nth(3 vals)) &&
            numberp(nth(4 vals))

            return(nil)
        )

        r=errset(m~>name nil)
        name=if(r && stringp(car(r)) then car(r) else "mosaic")

        return(list(
            master
            nth(0 vals)
            orient
            nth(1 vals)
            nth(2 vals)
            nth(3 vals)
            nth(4 vals)
            name
        ))
    )
)

; Child placement records of one layout master:
;   ('inst   master transform name)
;   ('mosaic master xy orient rows columns uX uY name)
procedure(flChildRecords(cv)
    prog((records r master info type)
        foreach(inst cv~>instances
            type=inst~>objType

            cond(
                (type=="inst"
                    r=errset(inst~>master nil)
                    master=if(r then car(r) else nil)

                    when(master
                        records=cons(
                            list('inst master inst~>transform inst~>name)
                            records
                        )
                    )
                )
                (type=="mosaic" || type=="mosaicInst"
                    nil
                )
                (t
                    flUnsupported=flUnsupported+1
                )
            )
        )

        foreach(m cv~>mosaics
            info=if(flTraverseMosaics then flMosaicInfo(m) else nil)

            if(info then
                records=cons(cons('mosaic info) records)
            else
                flUnsupported=flUnsupported+1
            )
        )

        return(reverse(records))
    )
)

procedure(flChildList(cv)
    car(flChildTable[cv])
)

; Visit every unique layout master once (BOTTOM only).
procedure(flCollectMasters(cv depth stack)
    prog((records)
        when(member(cv stack)
            flTraversalLimited=t
            return(nil)
        )

        when(flChildTable[cv]
            return(t)
        )

        when(flMasterCount>=flMaxVisits || depth>flMaxDepth
            flTraversalLimited=t
            return(nil)
        )

        flHardTimeCheck()
        flMasterCount=flMasterCount+1
        flMasters=cons(cv flMasters)

        records=flChildRecords(cv)
        flChildTable[cv]=list(records)

        foreach(rec records
            flCollectMasters(cadr(rec) depth+1 cons(cv stack))
        )

        return(t)
    )
)

; A master is relevant when it holds a target-name label or is a chosen block.
procedure(flOwnRelevant(cv)
    prog(()
        when(member(cv flScopeSet)
            return(t)
        )

        ; Parent of a cell searched for an instance target (BOTTOM).
        when(flCellTargets
            foreach(rec flChildList(cv)
                when(member(cadr(rec) flCellTargets)
                    return(t)
                )
            )
        )

        foreach(label car(flLayoutIndex(cv))
            when(stringp(label~>theLabel) && flNameTable[label~>theLabel]
                return(t)
            )
        )

        return(nil)
    )
)

procedure(flNeeded(cv)
    prog((state result)
        state=flNeedTable[cv]

        when(state=='yes
            return(t)
        )

        when(state
            return(nil)
        )

        flNeedTable[cv]='pending
        result=flOwnRelevant(cv)

        foreach(rec flChildList(cv)
            when(!result && flNeeded(cadr(rec))
                result=t
            )
        )

        flNeedTable[cv]=if(result then 'yes else 'no)
        return(result)
    )
)

; Expand placements (including mosaic elements) only into relevant subtrees.
procedure(flExpandOccurrences(cv transform path depth)
    prog((child xy rows cols ux uy row col tr)
        when(flVisits>=flMaxVisits || depth>flMaxDepth
            flTraversalLimited=t
            return(nil)
        )

        flVisits=flVisits+1
        flHardTimeCheck()

        flOccurrences=cons(
            list(cv transform path depth)
            flOccurrences
        )

        foreach(rec flChildList(cv)
            child=cadr(rec)

            when(flNeeded(child)
                if(car(rec)=='inst then
                    flExpandOccurrences(
                        child
                        dbConcatTransform(nth(2 rec) transform)
                        flJoin(path nth(3 rec))
                        depth+1
                    )
                else
                    xy=nth(2 rec)
                    rows=nth(4 rec)
                    cols=nth(5 rec)
                    ux=nth(6 rec)
                    uy=nth(7 rec)
                    row=0

                    while(row<rows
                        col=0

                        while(col<cols
                            if(flVisits<flMaxVisits then
                                tr=list(
                                    list(
                                        car(xy)+col*ux
                                        cadr(xy)+row*uy
                                    )
                                    nth(3 rec)
                                    1.0
                                )

                                flExpandOccurrences(
                                    child
                                    dbConcatTransform(tr transform)
                                    flJoin(
                                        path
                                        sprintf(nil "%s[%d,%d]"
                                            nth(8 rec) row col
                                        )
                                    )
                                    depth+1
                                )

                                col=col+1
                            else
                                flTraversalLimited=t
                                col=cols
                                row=rows
                            )
                        )

                        row=row+1
                    )
                )
            )
        )

        return(t)
    )
)

procedure(flIdentityNames(pairs)
    prog((names)
        foreach(pair pairs
            unless(member(car(pair) names)
                names=cons(car(pair) names)
            )
        )
        return(names)
    )
)

procedure(flIdentityCount(cv names)
    prog((seen)
        foreach(label cadr(flLayoutIndex(cv))
            when(member(label~>theLabel names)
                unless(member(label~>theLabel seen)
                    seen=cons(label~>theLabel seen)
                )
            )
        )
        return(length(seen))
    )
)

; Number of distinct names of table tbl found as identity labels in cv.
procedure(flIdentityCountT(cv tbl)
    prog((seen n)
        seen=makeTable('flCountSeen nil)
        n=0

        foreach(label cadr(flLayoutIndex(cv))
            when(tbl[label~>theLabel] && !seen[label~>theLabel]
                seen[label~>theLabel]=t
                n=n+1
            )
        )

        return(n)
    )
)

; Masters placed anywhere below master `from` (a table), built once per
; run and reused: large blocks ask this for every master.
procedure(flReachSet(from)
    prog((below stack cv)
        unless(boundp('flReachTable) && tablep(flReachTable)
            flReachTable=makeTable('flReachTable nil)
        )

        below=flReachTable[from]
        when(below return(below))

        below=makeTable('flReachSet nil)
        stack=list(from)

        while(stack
            cv=car(stack)
            stack=cdr(stack)

            foreach(rec flChildList(cv)
                unless(below[cadr(rec)]
                    below[cadr(rec)]=t
                    stack=cons(cadr(rec) stack)
                )
            )
        )

        flReachTable[from]=below
        return(below)
    )
)

; True when master `target` is placed somewhere below master `from`.
procedure(flReaches(from target)
    prog((below)
        below=flReachSet(from)
        return(if(below[target] then t else nil))
    )
)

; Seconds since the search started.
procedure(flElapsed()
    if(boundp('flStartTime) && stringp(flStartTime) then
        compareTime(getCurrentTime() flStartTime)
    else
        0
    )
)

; Clock read on every 20th call only (cheap in tight loops).
procedure(flClock()
    prog(()
        flTimeTicks=flTimeTicks+1

        when(flTimeTicks==1 || zerop(mod(flTimeTicks 20))
            flLastElapsed=flElapsed()
        )

        return(flLastElapsed)
    )
)

; Time limit for the pin guide (S2L) and the schematic walk and trace
; (L2S). Stays t once reached; the marks found so far are kept.
procedure(flSoftTimeUp()
    prog(()
        when(flTimeStopped return(t))

        when(
            numberp(flTimeoutSeconds) &&
            flTimeoutSeconds>0 &&
            flClock()>=flTimeoutSeconds

            flTimeStopped=t
        )

        return(flTimeStopped)
    )
)

; Last resort for the whole search at twice the limit: the search fails
; and its new visuals are cleared.
procedure(flHardTimeCheck()
    when(
        numberp(flTimeoutSeconds) &&
        flTimeoutSeconds>0 &&
        flClock()>=2*flTimeoutSeconds

        flHardStopped=t
        error(sprintf(nil "Finder: search stopped after %d s." flLastElapsed))
    )
    t
)

; "3 s", or "<1 s".
procedure(flTimeText()
    prog((e)
        e=flElapsed()
        return(if(e<1 then "<1 s" else sprintf(nil "%d s" e)))
    )
)

; Return (scopes reason).
; CURRENT: the edit cell.
; BOTTOM: every layout master with the strongest endpoint instance-name
; label evidence. Cell names are not compared.
; A winner placed inside another winner is dropped: the outer block
; reaches it through its own instance-name labels (e.g. bus units).
; `evidence`: names used instead of the endpoint names (all instance names
; of a block schematic when the endpoints were reached through that block).
; True when master cv is a saved-cell layout or placed inside one.
procedure(flInsideSource(cv)
    prog((found)
        foreach(m flSourceMasters
            when(!found && or(m==cv flReaches(m cv))
                found=t
            )
        )
        return(found)
    )
)

procedure(flChooseScopes(root pairs @optional evidence)
    prog((names count best hits winners outer nested tbl src)
        unless(flBottomMode
            return(list(list(root) nil))
        )

        names=if(evidence then evidence else flIdentityNames(pairs))

        ; The layout of the schematic cell the names were saved in
        ; (blk_gen -> blk_gen), when it holds the endpoint labels. Auto
        ; names (I59, I210) of unrelated cells are then never used.
        unless(evidence
            foreach(m flSourceMasters
                when(flIdentityCount(m names)>0
                    src=cons(m src)
                )
            )

            when(src
                return(list(reverse(src) nil))
            )
        )

        count=length(names)
        best=0
        tbl=makeTable('flEvidence nil)

        foreach(n names
            tbl[n]=t
        )

        ; Saved cell found but its labels are in sub-cells: look only inside it.
        foreach(cv flMasters
            hits=if(
                or(
                    evidence
                    !flSourceMasters
                    flInsideSource(cv)
                )
            then
                flIdentityCountT(cv tbl)
            else
                0
            )

            cond(
                (hits>best
                    best=hits
                    winners=list(cv)
                )
                (hits>0 && hits==best
                    winners=cons(cv winners)
                )
            )
        )

        when(best==0
            return(list(
                nil
                "No layout block has any endpoint instance-name label"
            ))
        )

        when(best==1 && count>1 && length(winners)>1
            return(list(
                nil
                sprintf(nil
                    "Only 1 of %d endpoint instance names matched, in %d blocks"
                    count length(winners)
                )
            ))
        )

        winners=reverse(winners)

        foreach(cv winners
            nested=nil

            foreach(other winners
                when(!nested && other!=cv && flReaches(other cv)
                    nested=t
                )
            )

            unless(nested
                outer=cons(cv outer)
            )
        )

        return(list(
            if(outer then reverse(outer) else winners)
            nil
        ))
    )
)

; Short text such as "blk_gen, temp_blk_gen".
procedure(flCellListText(cvs)
    prog((text count)
        text=""
        count=0

        foreach(cv cvs
            when(count<4
                text=strcat(
                    text
                    if(count>0 then ", " else "")
                    cv~>cellName
                )
            )
            count=count+1
        )

        when(count>4
            text=strcat(text sprintf(nil ", +%d more" count-4))
        )

        return(text)
    )
)

; Mark labels named `innerName` in one occurrence (net label of the same
; signal under the block's own name). Return the number marked.
procedure(flMarkInnerLabels(occ innerName hs)
    prog((count)
        count=0

        foreach(label car(flLayoutIndex(car(occ)))
            when(label~>theLabel==innerName
                flMark(
                    hs
                    dbTransformPoint(label~>xy cadr(occ))
                    dbTransformBBox(label~>bBox cadr(occ))
                )
                count=count+1
            )
        )

        return(count)
    )
)

; ---- Placed objects: instances and mosaic elements ----
; A mosaic element is ('flElem master transform name cellName bBox).
; The name is "<mosaic>[row,col]", counted from the lower-left element.

procedure(flElemP(x)
    listp(x) && car(x)=='flElem
)

procedure(flObjMaster(x)
    if(flElemP(x) then
        nth(1 x)
    else
        car(errset(x~>master nil))
    )
)

procedure(flObjTransform(x)
    if(flElemP(x) then nth(2 x) else x~>transform)
)

procedure(flObjName(x)
    if(flElemP(x) then nth(3 x) else flName(x))
)

procedure(flObjBBox(x)
    if(flElemP(x) then
        nth(5 x)
    else
        car(errset(x~>bBox nil))
    )
)

procedure(flObjCell(x)
    if(flElemP(x) then
        nth(4 x)
    else
        car(errset(x~>cellName nil))
    )
)

; Bounding box of bb after transform tr, normalized.
procedure(flTransformBox(bb tr)
    prog((out p)
        foreach(corner
            list(
                car(bb)
                cadr(bb)
                list(caar(bb) cadadr(bb))
                list(caadr(bb) cadar(bb))
            )

            p=dbTransformPoint(corner tr)
            out=flUnion(out list(p p))
        )

        return(out)
    )
)

; Element of a simple mosaic whose area holds point p, or nil.
; Element areas are cut from the mosaic bounding box with the pitch, so
; the result does not depend on the sign of the pitch or on rotation.
; Where elements overlap, the element with the nearest center wins.
procedure(flMosaicElementAt(m p)
    prog((info master orient rows cols ux uy name r mb b0 w h
          row col bb c dx dy d best bestD tr)
        info=flMosaicInfo(m)
        unless(info return(nil))

        master=nth(0 info)
        orient=nth(2 info)
        rows=nth(3 info)
        cols=nth(4 info)
        ux=abs(nth(5 info))
        uy=abs(nth(6 info))
        name=nth(7 info)

        r=errset(m~>bBox nil)
        mb=if(r then car(r) else nil)
        unless(mb return(nil))

        r=errset(flTransformBox(master~>bBox list(0:0 orient 1.0)) nil)
        b0=if(r then car(r) else nil)
        unless(b0 return(nil))

        w=caadr(b0)-caar(b0)
        h=cadadr(b0)-cadar(b0)

        when(
            abs((caadr(mb)-caar(mb))-((cols-1)*ux+w))>0.01 ||
            abs((cadadr(mb)-cadar(mb))-((rows-1)*uy+h))>0.01

            return(nil)
        )

        row=0

        while(row<rows
            col=0

            while(col<cols
                bb=list(
                    list(caar(mb)+col*ux cadar(mb)+row*uy)
                    list(caar(mb)+col*ux+w cadar(mb)+row*uy+h)
                )

                when(flInside(p bb)
                    c=flCenter(bb)
                    dx=car(c)-car(p)
                    dy=cadr(c)-cadr(p)
                    d=dx*dx+dy*dy

                    when(!best || d<bestD
                        best=list(row col bb)
                        bestD=d
                    )
                )

                col=col+1
            )

            row=row+1
        )

        unless(best return(nil))

        bb=caddr(best)
        tr=list(
            list(caar(bb)-caar(b0) cadar(bb)-cadar(b0))
            orient
            1.0
        )

        return(list(
            'flElem
            master
            tr
            sprintf(nil "%s[%d,%d]" name car(best) cadr(best))
            master~>cellName
            bb
        ))
    )
)

; Placed object that holds point p: the instance itself, the mosaic
; element under p, or nil.
procedure(flHolder(inst p)
    prog((r type)
        r=errset(inst~>objType nil)
        type=if(r then car(r) else nil)

        unless(flInside(p inst~>bBox) return(nil))

        cond(
            (type=="inst" return(inst))
            (type=="mosaic"
                r=errset(flMosaicElementAt(inst p) nil)
                return(if(r then car(r) else nil))
            )
        )

        return(nil)
    )
)

; ---- Geometry terminals (option cells and resistor PCells) ----

; Value of a schematic property: instance property, symbol property, CDF.
procedure(flInstValue(inst pname)
    prog((r v props)
        r=errset(inst~>prop nil)
        props=if(r && listp(car(r)) then car(r) else nil)

        foreach(p props
            when(!v && p~>name==pname
                v=p~>value
            )
        )
        when(v return(v))

        r=errset(inst~>master~>prop nil)
        props=if(r && listp(car(r)) then car(r) else nil)

        foreach(p props
            when(!v && p~>name==pname
                v=p~>value
            )
        )
        when(v return(v))

        r=errset(
            get(cdfGetInstCDF(inst) stringToSymbol(pname))~>value
            nil
        )
        when(r && car(r) return(car(r)))

        return(nil)
    )
)

; "0.001" -> 0.001, "100M" -> 1e8, "1t" -> 1e12, "5K" -> 5000.0.
; M or meg is mega, m is milli. Returns nil when no number is found.
procedure(flParseOhm(v)
    prog((s n i num suffix first)
        when(numberp(v) return(v*1.0))
        unless(stringp(v) return(nil))

        s=v
        n=strlen(s)
        i=1

        while(i<=n &&
            member(
                substring(s i 1)
                list("0" "1" "2" "3" "4" "5" "6" "7" "8" "9" "." "+" "-")
            )
            i=i+1
        )

        when(i==1 return(nil))

        num=atof(substring(s 1 i-1))
        suffix=if(i<=n then substring(s i n-i+1) else "")
        first=if(strlen(suffix)>0 then substring(suffix 1 1) else "")

        cond(
            (suffix=="" return(num))
            (strlen(suffix)>=3 && lowerCase(substring(suffix 1 3))=="meg"
                return(num*1.0e6)
            )
            (first=="T" || first=="t" return(num*1.0e12))
            (first=="G" || first=="g" return(num*1.0e9))
            (first=="M" return(num*1.0e6))
            (first=="m" return(num*1.0e-3))
            (first=="K" || first=="k" return(num*1.0e3))
            (first=="u" return(num*1.0e-6))
            (first=="n" return(num*1.0e-9))
            (first=="p" return(num*1.0e-12))
            (first=="f" return(num*1.0e-15))
        )

        return(num)
    )
)

; Schematic instances behind the captured endpoints; read lazily.
procedure(flRememberInstance(inst instName)
    when(inst && stringp(instName)
        flSchInstances=cons(list(instName inst) flSchInstances)
    )
    t
)

; Schematic option state from the property r.
; Return (state raw ohm); state is 'on, 'off or nil. nil when unreadable.
procedure(flOptionStateOf(inst)
    prog((r raw ohm state)
        r=errset(flInstValue(inst flOptionProp) nil)
        raw=if(r then car(r) else nil)
        ohm=flParseOhm(raw)

        state=cond(
            (!ohm nil)
            (ohm<=flOptionOnMaxOhm 'on)
            (ohm>=flOptionOffMinOhm 'off)
            (t nil)
        )

        return(list(state raw ohm))
    )
)

; Layer names used directly in a master (no descent).
procedure(flShapeLayers(master)
    prog((r out)
        r=errset(master~>shapes nil)

        foreach(fig if(r then car(r) else nil)
            r=errset(fig~>layerName nil)

            when(r && stringp(car(r)) && !member(car(r) out)
                out=cons(car(r) out)
            )
        )

        return(out)
    )
)

; Two end points of a resistor PCell, in master coordinates.
; The two farthest end cells (cont mosaics); otherwise the ends of the
; resistor body shape.
procedure(flResistorEnds(master)
    prog((r centers best bestD d dx dy bb figBB w h cx cy)
        r=errset(master~>instances nil)

        foreach(inst if(r then car(r) else nil)
            when(member(inst~>cellName flResistorEndCells)
                centers=cons(flCenter(inst~>bBox) centers)
            )
        )

        when(length(centers)>=2
            bestD=-1.0

            foreach(a centers
                foreach(b centers
                    dx=car(a)-car(b)
                    dy=cadr(a)-cadr(b)
                    d=dx*dx+dy*dy

                    when(d>bestD
                        bestD=d
                        best=list(a b)
                    )
                )
            )

            return(best)
        )

        foreach(fig master~>shapes
            when(member(fig~>layerName flResistorLayers)
                figBB=fig~>bBox
                bb=flUnion(bb figBB)
            )
        )

        unless(bb return(nil))

        w=caadr(bb)-caar(bb)
        h=cadadr(bb)-cadar(bb)
        cx=(caar(bb)+caadr(bb))/2.0
        cy=(cadar(bb)+cadadr(bb))/2.0

        return(
            if(w>=h then
                list(list(caar(bb) cy) list(caadr(bb) cy))
            else
                list(list(cx cadar(bb)) list(cx cadadr(bb)))
            )
        )
    )
)

; Kind of a placed master, cached per run:
;   (option on)     marker layer found; on=t when the metal layer is present
;   (resistor ends) resistor body layer found
;   nil             ordinary cell (pin labels are used)
procedure(flMasterKind(master)
    prog((cached layers pair result isRes ends r)
        unless(flUseGeometryTerminals return(nil))

        cached=flKindTable[master]
        when(cached return(car(cached)))

        r=errset(length(master~>instances) nil)

        when(r && car(r)>flGeometryMaxInstances
            flKindTable[master]=list(nil)
            return(nil)
        )

        layers=flShapeLayers(master)

        foreach(p flOptionLayers
            when(!pair && member(car(p) layers)
                pair=p
            )
        )

        foreach(l flResistorLayers
            when(member(l layers) isRes=t)
        )

        cond(
            (pair
                result=list(
                    'option
                    if(member(cadr(pair) layers) then t else nil)
                    car(pair)
                    cadr(pair)
                )
            )
            (isRes
                ends=car(errset(flResistorEnds(master) nil))

                when(ends
                    result=list('resistor ends)
                )
            )
        )

        flKindTable[master]=list(result)
        return(result)
    )
)

; Terminal points of a geometry-terminal cell in the parent coordinates.
; Option: instance center. Resistor: both ends. Otherwise nil.
procedure(flSpecialPoints(inst)
    prog((master kind tr points)
        master=flObjMaster(inst)
        unless(master return(nil))

        kind=flMasterKind(master)
        unless(kind return(nil))

        tr=flObjTransform(inst)

        cond(
            ((car(kind)=='option)
                return(list(
                    dbTransformPoint(flCenter(master~>bBox) tr)
                ))
            )
            ((car(kind)=='resistor)
                foreach(p cadr(kind)
                    points=cons(dbTransformPoint(p tr) points)
                )
                return(reverse(points))
            )
        )

        return(nil)
    )
)

; Text for the REQUIRED line: "", " (option OFF)" or " (resistor ends)".
procedure(flSpecialTag(inst)
    prog((master kind)
        master=flObjMaster(inst)
        unless(master return(""))

        kind=flMasterKind(master)

        cond(
            (!kind return(""))
            ((car(kind)=='option)
                return(
                    if(cadr(kind) then " (option ON)" else " (option OFF)")
                )
            )
            (t return(" (resistor)"))
        )

        return("")
    )
)

; Layout option state against the schematic property r.
procedure(flCheckOption(inst instName)
    prog((r master kind rec info layoutOn schOn msg)
        master=flObjMaster(inst)
        unless(master return(nil))

        kind=flMasterKind(master)
        unless(kind && car(kind)=='option return(nil))

        layoutOn=cadr(kind)
        rec=assoc(instName flCurrentSchInsts || flSchInstances)
        r=if(rec then errset(flOptionStateOf(cadr(rec)) nil) else nil)
        info=if(r then car(r) else nil)

        unless(info && car(info)
            flNote(sprintf(nil
                "[OPTION] Schematic ON/OFF unknown for %L (property %s=%L); layout is %s"
                instName flOptionProp
                if(info then cadr(info) else nil)
                if(layoutOn then "ON" else "OFF")
            ) t)
            return(nil)
        )

        schOn=(car(info)=='on)

        when(schOn!=layoutOn
            msg=sprintf(nil
                "[OPTION] %s: option mismatch - schematic %s (%s=%L), layout %s (%s %s)"
                instName
                if(schOn then "ON" else "OFF")
                flOptionProp cadr(info)
                if(layoutOn then "ON" else "OFF")
                master~>cellName
                if(layoutOn then strcat("has " nth(3 kind)) else strcat("no " nth(3 kind)))
            )

            unless(member(msg flWarnings)
                flAlert(msg)
            )
        )

        return(t)
    )
)

; True when a label on `layer` can be a pin label: listed in
; flTerminalLabelLayers, or its name ends with flTerminalLabelSuffix.
procedure(flTerminalLayerP(layer)
    prog((n m)
        unless(stringp(layer) return(nil))
        when(member(layer flTerminalLabelLayers) return(t))
        unless(stringp(flTerminalLabelSuffix) return(nil))

        n=strlen(layer)
        m=strlen(flTerminalLabelSuffix)

        when(
            and(
                m>0
                n>=m
                substring(layer n-m+1 m)==flTerminalLabelSuffix
            )

            return(t)
        )

        return(nil)
    )
)

; Read terminal labels only one level inside the placed PCell/SCell.
procedure(flTerminalPoints(inst pinName)
    prog((points p master tr)
        master=flObjMaster(inst)
        unless(master return(nil))
        tr=flObjTransform(inst)

        foreach(fig master~>shapes
            when(
                fig~>objType=="label" &&
                fig~>theLabel==pinName &&
                flTerminalLayerP(fig~>layerName)

                p=dbTransformPoint(
                    fig~>xy tr
                )

                unless(member(p points)
                    points=cons(p points)
                )
            )
        )

        return(reverse(points))
    )
)

; Points of the other terminal of a swappable pair (MOS D/S) on a PCell
; instance, in the parent coordinates; nil when not applicable.
procedure(flSwapPoints(inst pinName)
    prog((master other)
        unless(flSwapPins && stringp(pinName) return(nil))

        master=flObjMaster(inst)
        unless(flPCellP(master) return(nil))

        foreach(pair flSwapPins
            when(!other && member(pinName pair)
                foreach(x pair
                    when(!other && x!=pinName
                        other=x
                    )
                )
            )
        )

        unless(other return(nil))
        return(flTerminalPoints(inst other))
    )
)

; Pin name of the swap partner, for messages ("S" for "D").
procedure(flSwapName(pinName)
    prog((other)
        foreach(pair flSwapPins
            when(!other && member(pinName pair)
                foreach(x pair
                    when(!other && x!=pinName
                        other=x
                    )
                )
            )
        )

        return(other)
    )
)

; "I25<7>" -> "I25". Names without an index are returned unchanged.
procedure(flNameBase(name)
    prog((tail)
        unless(stringp(name) return(nil))
        tail=rindex(name "<")

        if(tail && strlen(tail)<strlen(name) then
            return(substring(name 1 strlen(name)-strlen(tail)))
        else
            return(name)
        )
    )
)

; Instances identified by instance-name labels in cv.
; Evidence order: attached label > label inside exactly one instance
; > label inside overlapping instances.
procedure(flLabelCandidates(cv labels)
    prog((instances r parent hits attached uniqueHits multiHits elem)
        instances=cv~>instances

        foreach(label labels
            r=errset(label~>parent nil)
            parent=if(r then car(r) else nil)

            if(
                parent &&
                parent~>objType=="inst" &&
                member(parent instances)
            then
                unless(member(parent attached)
                    attached=cons(parent attached)
                )
            else
                hits=nil

                foreach(inst instances
                    elem=flHolder(inst label~>xy)

                    when(elem
                        hits=cons(elem hits)
                    )
                )

                cond(
                    (length(hits)==1
                        unless(member(car(hits) uniqueHits)
                            uniqueHits=cons(car(hits) uniqueHits)
                        )
                    )
                    (hits
                        foreach(inst hits
                            unless(member(inst multiHits)
                                multiHits=cons(inst multiHits)
                            )
                        )
                    )
                )
            )
        )

        return(reverse(attached || uniqueHits || multiHits))
    )
)

; Every instance that holds one of the labels: attached parent or an
; instance whose bounding box contains the label origin.
procedure(flLabelAllHits(cv labels)
    prog((r parent out elem)
        foreach(label labels
            r=errset(label~>parent nil)
            parent=if(r then car(r) else nil)

            when(
                parent &&
                parent~>objType=="inst" &&
                !member(parent out)

                out=cons(parent out)
            )

            foreach(inst cv~>instances
                elem=flHolder(inst label~>xy)

                when(elem && !member(elem out)
                    out=cons(elem out)
                )
            )
        )

        return(reverse(out))
    )
)

; Leaf instance inside a block master that plays the role of `name`.
; Exact instance-name labels first, then labels with the same base name
; ("I25<0>" inside a bus unit placed for "I25<7>"). Several matches that
; all carry the pin are left unresolved instead of guessed.
procedure(flResolveInside(master name pinName depth)
    prog((key cached labels base candidates withPin result)
        key=list(master name pinName depth)
        cached=assoc(key flInsideCache)
        when(cached return(cadr(cached)))

        foreach(label cadr(flLayoutIndex(master))
            when(label~>theLabel==name
                labels=cons(label labels)
            )
        )

        unless(labels
            base=flNameBase(name)

            foreach(label cadr(flLayoutIndex(master))
                when(flNameBase(label~>theLabel)==base
                    labels=cons(label labels)
                )
            )
        )

        candidates=flLabelCandidates(master labels)

        cond(
            (length(candidates)==1
                result=car(candidates)
            )
            (candidates
                foreach(inst candidates
                    when(flPinPoints(inst name pinName depth)
                        withPin=cons(inst withPin)
                    )
                )

                when(length(withPin)==1
                    result=car(withPin)
                )
            )
        )

        flInsideCache=cons(
            list(key result)
            flInsideCache
        )

        return(result)
    )
)

; Terminal-label points of inst, in the coordinates of inst's parent.
; Pin labels are read only from the immediate master of the identified
; instance. When that master is a block (unit) without the pin label,
; descend through its instance-name labels to the leaf instance.
; MOS PCells carry no instance-name labels, so internal S/D are never used.
procedure(flPinPoints(inst name pinName depth)
    prog((points master inner tr q special)
        special=flSpecialPoints(inst)
        when(special return(special))

        points=flTerminalPoints(inst pinName)

        when(points || depth>=flPinDescendLimit
            return(points)
        )

        master=flObjMaster(inst)
        unless(master return(nil))

        inner=flResolveInside(master name pinName depth+1)
        unless(inner return(nil))

        tr=flObjTransform(inst)

        foreach(p flPinPoints(inner name pinName depth+1)
            q=dbTransformPoint(p tr)

            unless(member(q points)
                points=cons(q points)
            )
        )

        return(reverse(points))
    )
)

; Return (status instances).
;   'ok          one layout instance
;   'pinFiltered several name labels; only one instance has the pin
;   'candidate   several instances have the pin
;   'nopin       several instances; none has the pin
;   'unresolved  name label is not inside any instance
;   'missing     no instance-name label
; Overlapping bounding boxes (fillers, wells) resolved by the pin are 'ok.
; Missing identity does not prove missing geometry.
procedure(flResolveInstance(cv name pinName)
    prog((key cached labels candidates withPin result wide)
        key=list(cv name pinName)
        cached=assoc(key flResolveCache)
        when(cached return(cadr(cached)))

        foreach(label cadr(flLayoutIndex(cv))
            when(label~>theLabel==name
                labels=cons(label labels)
            )
        )

        candidates=flLabelCandidates(cv labels)

        cond(
            (!labels
                result=list('missing nil)
            )
            (!candidates
                result=list('unresolved nil)
            )
            (length(candidates)==1
                result=list('ok candidates)
            )
            (t
                foreach(inst candidates
                    when(flPinPoints(inst name pinName 0)
                        withPin=cons(inst withPin)
                    )
                )

                withPin=reverse(withPin)

                cond(
                    (length(withPin)==1
                        result=list(
                            if(length(labels)>1 then 'pinFiltered else 'ok)
                            withPin
                        )
                    )
                    (withPin
                        result=list('candidate withPin)
                    )
                    (t
                        result=list('nopin candidates)
                    )
                )
            )
        )

        ; The chosen instance has no pin (e.g. a guard ring around the
        ; resistor): retry with every instance that holds the label.
        when(
            (car(result)=='ok && !flPinPoints(car(cadr(result)) name pinName 0)) ||
            car(result)=='nopin

            wide=flLabelAllHits(cv labels)
            withPin=nil

            foreach(inst wide
                when(flPinPoints(inst name pinName 0)
                    withPin=cons(inst withPin)
                )
            )

            withPin=reverse(withPin)

            cond(
                (length(withPin)==1
                    result=list('ok withPin)
                )
                (withPin
                    result=list('candidate withPin)
                )
                (length(wide)>length(cadr(result))
                    result=list('nopin wide)
                )
            )
        )

        flResolveCache=cons(
            list(key result)
            flResolveCache
        )

        return(result)
    )
)

; Short text such as "I12(nand2), I15(inv1)".
procedure(flInstanceListText(insts)
    prog((text count)
        text=""
        count=0

        foreach(inst insts
            when(count<4
                text=strcat(
                    text
                    if(count>0 then ", " else "")
                    sprintf(nil "%s(%s)"
                        flObjName(inst) || "?"
                        flObjCell(inst) || "?"
                    )
                )
            )
            count=count+1
        )

        when(count>4
            text=strcat(text sprintf(nil ", +%d more" count-4))
        )

        return(text)
    )
)

; Mark every instance-name label `instName` of one occurrence.
procedure(flMarkNameLabels(occ instName hs)
    prog((count)
        count=0

        foreach(label cadr(flLayoutIndex(car(occ)))
            when(label~>theLabel==instName
                flMark(
                    hs
                    dbTransformPoint(label~>xy cadr(occ))
                    dbTransformBBox(label~>bBox cadr(occ))
                )
                count=count+1
            )
        )

        flLabelOnlyMarks=flLabelOnlyMarks+count
        return(count)
    )
)

; Points to mark for one resolved instance, in occurrence-master coordinates.
; Option/resistor (symmetric use): its instance-name label(s) only.
; Other cells: the pin positions.
procedure(flRequiredPoints(occ inst instName pinName)
    prog((master all own bb)
        master=flObjMaster(inst)

        unless(master && flMasterKind(master)
            return(flPinPoints(inst instName pinName 0))
        )

        bb=flObjBBox(inst)

        foreach(label cadr(flLayoutIndex(car(occ)))
            when(label~>theLabel==instName
                all=cons(label~>xy all)

                when(bb && flInside(label~>xy bb)
                    own=cons(label~>xy own)
                )
            )
        )

        return(reverse(own || all))
    )
)

; True when every placed object in insts (inside the occurrence at path)
; lies in a block where the net label was found (flLabelPaths).
procedure(flInLabelBlocks(path insts)
    prog((all)
        unless(flLabelPaths return(nil))
        all=t

        foreach(inst insts
            when(all
                unless(
                    stringp(flObjName(inst)) &&
                    flUnderLabel(flJoin(path flObjName(inst)) flLabelPaths)

                    all=nil
                )
            )
        )

        return(all)
    )
)

; True when one of the layout objects is a placed block for schematic
; cell `cell`: not a PCell, cell name equal to it or a name variant.
; A gate drawn flat (nch/pch PCells under the label) is not a block.
procedure(flPlacedBlockP(cell layInsts)
    prog((found master)
        foreach(x layInsts
            master=flObjMaster(x)

            when(
                !found &&
                master &&
                !flPCellP(master) &&
                car(flCellNameMatch(cell list(master) t))

                found=t
            )
        )

        return(found)
    )
)

; CURRENT: the pin of a block endpoint (e.g. Iblk_gen) is not in the edit
; cell. Its instance-name label is not marked; a note points to
; CURRENT TO BOTTOM. Return t when the endpoint is skipped.
; layInsts: layout objects found for the label. When none of them is a
; placed block (gate drawn flat), the endpoint is not skipped.
procedure(flBlockSkip(name path instName pinName @optional (layInsts 'none))
    prog((rec inst)
        when(flBottomMode return(nil))

        rec=assoc(instName flCurrentSchInsts || flSchInstances)
        inst=if(rec then cadr(rec) else nil)

        unless(
            inst &&
            car(errset(flBlockCellP(inst~>libName inst~>cellName) nil))

            return(nil)
        )

        unless(layInsts=='none
            unless(flPlacedBlockP(inst~>cellName layInsts)
                return(nil)
            )
        )

        flBlockSkips=flBlockSkips+1

        unless(member(inst~>cellName flSkipNames)
            flSkipNames=append(flSkipNames list(inst~>cellName))
        )

        flNote(sprintf(nil
            "[PIN-FIND] SKIP net=%L %s pin=%L: inside block %s; not in this cell, use CURRENT TO BOTTOM"
            name flJoin(path instName) pinName inst~>cellName
        ) t)

        return(t)
    )
)

; Schematic cell name of endpoint instance instName, or nil.
procedure(flSchCellOf(instName)
    prog((rec)
        rec=assoc(instName flCurrentSchInsts || flSchInstances)
        unless(rec return(nil))
        return(car(errset(cadr(rec)~>cellName nil)))
    )
)

; Elements of one child record of a layout master: list of (master
; transform) in that master's coordinates. A mosaic gives every element.
procedure(flRecordElems(rec)
    prog((out xy row col)
        if(car(rec)=='inst then
            out=list(list(cadr(rec) nth(2 rec)))
        else
            xy=nth(2 rec)
            row=0

            while(row<nth(4 rec)
                col=0

                while(col<nth(5 rec)
                    out=cons(
                        list(
                            cadr(rec)
                            list(
                                list(
                                    car(xy)+col*nth(6 rec)
                                    cadr(xy)+row*nth(7 rec)
                                )
                                nth(3 rec)
                                1.0
                            )
                        )
                        out
                    )
                    col=col+1
                )

                row=row+1
            )

            out=reverse(out)
        )

        return(out)
    )
)

; Placements of the masters `cells` directly in layout master `master`:
; instances, mosaic elements, and units inside a bundle (<cell>_x<N> or
; <cell>x<N>, e.g. bitcellx2 placed as a mosaic). Each is a placed object
; ('flElem master transform name cellName bBox) in `master` coordinates.
; noBundles=t: units inside a bundle are left out (CURRENT).
procedure(flCellPlacements(master cells @optional noBundles)
    prog((out)
        foreach(rec flChildList(master)
            foreach(e flRecordElems(rec)
                cond(
                    (member(car(e) cells)
                        out=cons(
                            list('flElem car(e) cadr(e) "" car(e)~>cellName nil)
                            out
                        )
                    )
                    (and(!noBundles flBundleOf(car(e) cells))
                        foreach(r2 flChildList(car(e))
                            foreach(e2 flRecordElems(r2)
                                when(member(car(e2) cells)
                                    out=cons(
                                        list(
                                            'flElem
                                            car(e2)
                                            dbConcatTransform(cadr(e2) cadr(e))
                                            ""
                                            car(e2)~>cellName
                                            nil
                                        )
                                        out
                                    )
                                )
                            )
                        )
                    )
                )
            )
        )

        return(reverse(out))
    )
)

; Members of schematic cell `cell` in the schematic that holds schInst.
procedure(flSchCellCount(schInst cell)
    prog((cv n)
        cv=car(errset(schInst~>cellView nil))
        n=0

        foreach(i if(cv then cv~>instances else nil)
            when(i~>cellName==cell && !flPinSymbolP(i)
                n=n+max(1 length(flExpand(i~>name)))
            )
        )

        return(n)
    )
)

; Endpoints of the current group on schematic cell `cell` with pin
; `pinName` (distinct instances).
procedure(flPairCellCount(cell pinName)
    prog((seen)
        foreach(pair flCurrentPairs
            when(
                cadr(pair)==pinName &&
                !member(car(pair) seen) &&
                flSchCellOf(car(pair))==cell

                seen=cons(car(pair) seen)
            )
        )

        return(length(seen))
    )
)

; CURRENT: schematic block instance `inst` is placed directly in the edit
; cell (instance, mosaic or bundle unit) and every placement carries pin
; label `pinName` at the top level of its layout.
procedure(flBlockPinHere(inst pinName)
    prog((match places ok)
        match=flCellNameMatch(inst~>cellName flMasters t)
        unless(car(match) return(nil))

        places=flCellPlacements(flRootCV car(match) t)
        unless(places return(nil))

        ok=t

        foreach(p places
            unless(flTerminalPoints(p pinName)
                ok=nil
            )
        )

        return(ok)
    )
)

; BOTTOM: placements of the saved schematic cell's layout (flSourceMasters)
; that hold occurrence `occ`, not `occ` itself.
procedure(flSourceOccsOf(occ)
    prog((out)
        foreach(o flOccurrences
            when(
                and(
                    member(car(o) flSourceMasters)
                    caddr(o)!=caddr(occ)
                    flUnderPath(caddr(occ) caddr(o))
                )

                out=cons(o out)
            )
        )

        return(out)
    )
)

; Endpoint with no instance-name label: its pin is marked by cell name.
; Placements of its schematic cell (same name, or a name variant for
; blocks) in the occurrence: instances, mosaic elements and units inside
; a bundle.
;   one placement       its pin gets the donut
;   several             only when every schematic instance of that cell
;                       in the block is on this net with this pin and the
;                       counts match (e.g. 16 bitcell on a bit line):
;                       every placement's pin gets the donut, done once
;   otherwise           nothing is marked (which is which is not known)
; Not placed in `occ` (BOTTOM): the layout of the saved schematic cell
; around it is tried (noUp=t for that retry).
; Return t (marked), 'done (handled together with the other instances of
; the cell) or a reason string for the CIW ('none: not placed, retry only).
procedure(flMarkPinByCell(occ name instName pinName hs @optional noUp)
    prog((rec schInst cell match places n key memo schCount netCount
          found points swap point anySwap up r tried bundles)
        rec=assoc(instName flCurrentSchInsts || flSchInstances)
        schInst=if(rec then cadr(rec) else nil)
        unless(schInst return("schematic instance not found"))

        cell=car(errset(schInst~>cellName nil))
        unless(stringp(cell) return("cell name not known"))

        ; Several placements are decided once per cell and pin.
        key=sprintf(nil "%s|%s|%s|%s" name caddr(occ) cell pinName)
        memo=flPinGroupMemo[key]

        when(memo=='marked
            flFoundPins=flFoundPins+1
            return(t)
        )
        when(memo return('done))

        match=flCellNameMatch(
            cell
            flMasters
            car(errset(flBlockCellP(schInst~>libName cell) nil))
        )
        unless(car(match)
            return(sprintf(nil "no layout cell %s" cell))
        )

        ; CURRENT: this level only (no units inside a bundle).
        places=flCellPlacements(car(occ) car(match) !flBottomMode)
        n=length(places)

        ; CURRENT: the cell is only inside bundles here (bitcell in
        ; bitcellx2): below this cell, said once for the cell and pin.
        when(and(n==0 !flBottomMode flCellPlacements(car(occ) car(match)))
            foreach(rec flChildList(car(occ))
                when(
                    and(
                        flBundleOf(cadr(rec) car(match))
                        !member(cadr(rec)~>cellName bundles)
                    )

                    bundles=cons(cadr(rec)~>cellName bundles)
                )
            )

            flPinGroupMemo[key]='failed

            flSoftAlert(sprintf(nil
                "[S2L] %s: %s is inside %s (below this cell) - pin %s not marked in CURRENT; use CURRENT TO BOTTOM"
                name cell flNameListText(reverse(bundles)) pinName
            ))

            return('done)
        )

        when(n==0
            ; BOTTOM: the cell chosen by labels may hold only some of the
            ; endpoints (arr_unit1 in blk_arr): try the saved cell.
            unless(noUp
                foreach(o flSourceOccsOf(occ)
                    r=flMarkPinByCell(o name instName pinName hs t)
                    tried=cons(car(o)~>cellName tried)

                    cond(
                        (r==t
                            up=t
                        )
                        (and(r=='done up!=t)
                            up='done
                        )
                        (and(stringp(r) !up)
                            up=r
                        )
                    )
                )

                when(up return(up))

                when(tried
                    return(sprintf(nil "%s is not placed in %s or %s"
                        cell car(occ)~>cellName car(tried)
                    ))
                )
            )

            return(
                if(noUp then
                    'none
                else
                    sprintf(nil "%s is not placed in %s" cell car(occ)~>cellName)
                )
            )
        )

        when(n>1
            schCount=flSchCellCount(schInst cell)
            netCount=flPairCellCount(cell pinName)

            unless(netCount==n && schCount==n
                flPinGroupMemo[key]='failed

                flSoftAlert(sprintf(nil
                    "[S2L] %s: %d %s have no instance-name label%s - not marked (%d on this net, %d in schematic, %d in layout; which is which is not known)"
                    name netCount cell flWhere(caddr(occ))
                    netCount schCount n
                ))

                return('done)
            )
        )

        ; Every placement must carry the pin label.
        foreach(p places
            points=flTerminalPoints(p pinName)

            if(points then
                found=cons(list(p points) found)
            else
                unless(n>1
                    return(sprintf(nil "pin %s label not found in %s" pinName cell))
                )

                flPinGroupMemo[key]='failed

                flSoftAlert(sprintf(nil
                    "[S2L] %s: %d %s have no instance-name label%s - not marked (pin %s label not found in %s)"
                    name n cell flWhere(caddr(occ)) pinName cell
                ))

                return('done)
            )
        )

        foreach(f reverse(found)
            swap=flSwapPoints(car(f) pinName)

            if(swap then
                anySwap=t

                foreach(p append(cadr(f) swap)
                    point=dbTransformPoint(p cadr(occ))
                    flMarkCandidate(hs point)
                    flCandidateMarks=flCandidateMarks+1
                )
            else
                foreach(p cadr(f)
                    point=dbTransformPoint(p cadr(occ))
                    flMark(hs point list(point point))
                    flPinMarks=flPinMarks+1
                )
            )
        )

        if(anySwap then
            flCandidatePins=flCandidatePins+1
        else
            flFoundPins=flFoundPins+1
        )

        cond(
            (n>1
                flPinGroupMemo[key]='marked

                flNote(sprintf(nil
                    "[S2L] %s: %d %s have no instance-name label%s - all %d are on this net, pin %s marked on all%s"
                    name n cell flWhere(caddr(occ)) n pinName
                    if(anySwap then " (S/D may be swapped)" else "")
                ))
            )
            (anySwap
                flNote(sprintf(nil
                    "[S2L] %s: %s has no instance-name label%s - %s and %s boxed on %s (by cell name; S/D may be swapped)"
                    name instName flWhere(caddr(occ)) pinName flSwapName(pinName)
                    cell
                ))
            )
            (t
                flNote(sprintf(nil
                    "[S2L] %s: %s has no instance-name label%s - pin %s marked on %s (by cell name)"
                    name instName flWhere(caddr(occ)) pinName cell
                ))
            )
        )

        return(t)
    )
)

; Warning text for an endpoint whose pin position is unknown.
procedure(flNoPinText(name pinName instName path)
    prog((cell)
        cell=flSchCellOf(instName)

        return(sprintf(nil
            "[S2L] %s: pin %s of %s%s not found%s (no pin label) - instance label marked"
            name pinName instName
            if(stringp(cell) then sprintf(nil " (%s)" cell) else "")
            flWhere(path)
        ))
    )
)

procedure(flMarkRequiredPins(occ name pairs hs)
    prog((transform path resolved status insts points point
          instName pinName cellName message swap reason)

        transform=cadr(occ)
        path=caddr(occ)
        ; Endpoints of this group, for the cell-name counts.
        flCurrentPairs=pairs

        foreach(pair pairs
            instName=car(pair)
            pinName=cadr(pair)
            flExpectedPins=flExpectedPins+1

            resolved=flResolveInstance(car(occ) instName pinName)
            status=car(resolved)
            insts=cadr(resolved)

            ; The endpoint block holds the net label itself: that label is
            ; the mark, its terminal is not marked.
            when(insts && flInLabelBlocks(path insts)
                status='labeled
            )

            cond(
                (status=='labeled
                    flFoundPins=flFoundPins+1

                    flDetail(sprintf(nil
                        "[PIN-FIND] LABELED BLOCK net=%L path=%s instance=%L pin=%L; net label marked instead"
                        name path instName pinName
                    ))
                )

                (status=='missing
                    ; No name label: its pin by cell name if certain; else
                    ; CIW only (popup only when nothing was marked).
                    ; CURRENT: an instance-name label in a lower cell means
                    ; the instance is below this level: not marked here.
                    reason=if(and(!flBottomMode flLabelKnown(instName)) then
                        'below
                    else
                        flMarkPinByCell(occ name instName pinName hs)
                    )

                    when(reason=='below
                        cellName=flSchCellOf(instName)

                        message=sprintf(nil
                            "[S2L] %s: %s%s label is below this cell - not marked in CURRENT; use CURRENT TO BOTTOM"
                            name
                            instName
                            if(stringp(cellName) then
                                sprintf(nil " (%s)" cellName)
                            else
                                ""
                            )
                        )

                        unless(member(message flWarnings)
                            flSoftAlert(message)
                        )
                    )

                    unless(reason==t
                        flMissingIdentity=flMissingIdentity+1
                    )

                    ; String: this endpoint alone, with the reason.
                    ; 'done: the cell's instances were reported together.
                    when(stringp(reason)
                        cellName=flSchCellOf(instName)

                        message=sprintf(nil
                            "[S2L] %s: %s%s has no instance-name label%s - not marked (%s)"
                            name
                            instName
                            if(stringp(cellName) then
                                sprintf(nil " (%s)" cellName)
                            else
                                ""
                            )
                            flWhere(path)
                            reason
                        )

                        unless(member(message flWarnings)
                            flSoftAlert(message)
                        )
                    )
                )

                (status=='ok || status=='pinFiltered
                    points=flRequiredPoints(occ car(insts) instName pinName)
                    swap=if(points then flSwapPoints(car(insts) pinName) else nil)

                    cond(
                        (swap
                            ; MOS S/D may be swapped in layout: box both.
                            foreach(p append(points swap)
                                point=dbTransformPoint(p transform)
                                flMarkCandidate(hs point)
                                flCandidateMarks=flCandidateMarks+1
                            )

                            flCandidatePins=flCandidatePins+1

                            flNote(sprintf(nil
                                "[S2L] %s: %s pin %s%s - %s and %s boxed (S/D may be swapped, check which)"
                                name instName pinName flWhere(path)
                                pinName flSwapName(pinName)
                            ))
                        )
                        (points
                            foreach(p points
                                point=dbTransformPoint(p transform)
                                flMark(hs point list(point point))
                                flPinMarks=flPinMarks+1
                            )

                            flFoundPins=flFoundPins+1

                            flDetail(sprintf(nil
                                "[PIN-FIND] REQUIRED net=%L path=%s instance=%L pin=%L%s"
                                name path instName pinName
                                flSpecialTag(car(insts))
                            ))

                            flCheckOption(car(insts) instName)

                            when(status=='pinFiltered
                                flWarn(sprintf(nil
                                    "[S2L] %s: duplicate label %s%s - marked %s (has pin %s)"
                                    name instName flWhere(path)
                                    flInstanceListText(insts) pinName
                                ))
                            )
                        )
                        (t
                            unless(flBlockSkip(name path instName pinName insts)
                                flMissingPins=flMissingPins+1
                                flMarkNameLabels(occ instName hs)
                                flWarn(flNoPinText(name pinName instName path))
                            )
                        )
                    )
                )

                (status=='candidate
                    foreach(inst insts
                        foreach(p append(
                                flRequiredPoints(occ inst instName pinName)
                                flSwapPoints(inst pinName)
                            )
                            point=dbTransformPoint(p transform)
                            flMarkCandidate(hs point)
                            flCandidateMarks=flCandidateMarks+1
                        )
                    )

                    flCandidatePins=flCandidatePins+1

                    flWarn(sprintf(nil
                        "[S2L] %s: %s on %d instances%s (%s) - all boxed, check which"
                        name instName
                        length(insts)
                        flWhere(path)
                        flInstanceListText(insts)
                    ))
                )

                (status=='nopin
                    unless(flBlockSkip(name path instName pinName insts)
                        flAmbiguousPins=flAmbiguousPins+1
                        flMarkNameLabels(occ instName hs)
                        flWarn(flNoPinText(name pinName instName path))
                    )
                )

                (t
                    unless(flBlockSkip(name path instName pinName nil)
                        flAmbiguousPins=flAmbiguousPins+1
                        flMarkNameLabels(occ instName hs)

                        flWarn(sprintf(nil
                            "[S2L] %s: label %s is not on any instance%s - name label marked"
                            name instName flWhere(path)
                        ))
                    )
                )
            )
        )

        return(t)
    )
)

; ---- Schematic descent below unlabeled block endpoints (BOTTOM) ----

; True when `name` is an instance-name label in any collected layout master.
procedure(flLabelKnown(name)
    unless(flKnownLabels
        flKnownLabels=makeTable('flKnownLabels nil)

        foreach(cv flMasters
            foreach(label cadr(flLayoutIndex(cv))
                flKnownLabels[label~>theLabel]=t
            )
        )
    )

    flKnownLabels[name]
)

; Signal inside a block schematic behind terminal `pinName`.
procedure(flTermSignal(child pinName)
    prog((r name)
        r=errset(dbFindSigByName(child pinName) nil)
        when(r && car(r) return(pinName))

        foreach(term child~>terminals
            when(!name && term~>name==pinName
                r=errset(term~>net~>name nil)
                when(r && stringp(car(r)) name=car(r))
            )
        )

        return(name)
    )
)

; (instName schematicInstance) for the endpoint names of one schematic.
procedure(flSchInstMap(cv pairs)
    prog((out)
        foreach(pair pairs
            unless(assoc(car(pair) out)
                foreach(inst cv~>instances
                    when(
                        !assoc(car(pair) out) &&
                        flContains(inst~>name car(pair))

                        out=cons(list(car(pair) inst) out)
                    )
                )
            )
        )

        return(out)
    )
)

; Every instance name of a schematic (pins excluded): block fingerprint.
procedure(flSchInstNames(cv)
    prog((out)
        foreach(inst cv~>instances
            unless(
                flPinSymbolP(inst) ||
                car(errset(inst~>libName nil))=="basic"

                foreach(n flExpand(inst~>name) || list(inst~>name)
                    out=cons(n out)
                )
            )
        )

        return(out)
    )
)

; Layout master cv may hold a block reached below parentScopes.
; CURRENT: only the edit cell itself.
; BOTTOM: anywhere for the first level ('top), else strictly inside a
; parent block.
procedure(flMatchAllowed(cv parentScopes)
    prog((ok)
        unless(flBottomMode return(cv==flRootCV))
        when(parentScopes=='top return(t))

        foreach(p parentScopes
            when(!ok && p!=cv && flReaches(p cv)
                ok=t
            )
        )

        return(ok)
    )
)

; Layout masters (from `masters`) named like schematic cell `cell`.
; Return (masters kind): kind "name" (same name) or "variant"
; (blk_gen_xxx / xxx_blk_gen, outermost ones only). Variants are tried only
; when `variants` is t (block cells) and no master has the same name.
procedure(flCellNameMatch(cell masters variants)
    prog((exact vars outer nested n cn)
        unless(stringp(cell) return(list(nil nil)))

        foreach(m masters
            when(m~>cellName==cell
                exact=cons(m exact)
            )
        )

        when(exact return(list(reverse(exact) "name")))
        unless(variants return(list(nil nil)))

        n=strlen(cell)

        foreach(m masters
            cn=m~>cellName

            when(
                and(
                    stringp(cn)
                    strlen(cn)>n+1
                    or(
                        substring(cn 1 n+1)==strcat(cell "_")
                        substring(cn strlen(cn)-n n+1)==strcat("_" cell)
                    )
                )

                vars=cons(m vars)
            )
        )

        ; A variant placed inside another variant is a part of it
        ; (blk_gen_u01 inside temp_blk_gen): keep the outer ones.
        foreach(m vars
            nested=nil

            foreach(o vars
                when(!nested && o!=m && flReaches(o m)
                    nested=t
                )
            )

            unless(nested
                outer=cons(m outer)
            )
        )

        when(outer return(list(outer "variant")))
        return(list(nil nil))
    )
)

; Note when a name variant stands for the schematic cell; printed in the
; CIW only when several variants are used.
procedure(flVariantNote(cell match)
    when(cadr(match)=="variant"
        flNote(
            sprintf(nil
                "[S2L] %s: layout %s used (name variant)%s"
                cell
                flCellListText(car(match))
                if(length(car(match))>1 then " - all used" else "")
            )
            length(car(match))<2
        )
    )
    t
)

; Layout masters that correspond to block schematic `child`.
; Return (scopes match): match is "name", "variant" (blk_gen_xxx,
; xxx_blk_gen) or the label share (0..1). Cached per block and parent.
procedure(flMatchBlocks(child parentScopes)
    prog((cached result)
        unless(boundp('flMatchCache) && tablep(flMatchCache)
            flMatchCache=makeTable('flMatchCache nil)
        )

        cached=assoc(parentScopes flMatchCache[child])
        when(cached return(cadr(cached)))

        result=flMatchBlocksNow(child parentScopes)
        flMatchCache[child]=cons(list(parentScopes result) flMatchCache[child])
        return(result)
    )
)

procedure(flMatchBlocksNow(child parentScopes)
    prog((allowed byName names e tbl best winners score)
        foreach(cv flMasters
            when(flMatchAllowed(cv parentScopes)
                allowed=cons(cv allowed)
            )
        )

        allowed=reverse(allowed)

        when(flUseCellNameMatch
            byName=flCellNameMatch(
                child~>cellName
                allowed
                car(errset(flBlockCellP(child~>libName child~>cellName) nil))
            )

            when(car(byName)
                flVariantNote(child~>cellName byName)
                return(byName)
            )
        )

        names=flSchInstNames(child)
        e=length(names)
        best=0.0

        unless(e>0 return(list(nil 0.0)))

        tbl=makeTable('flFingerprint nil)

        foreach(n names
            tbl[n]=t
        )

        foreach(cv allowed
            score=flIdentityCountT(cv tbl)*1.0/e

            cond(
                (score>best+1.0e-9
                    best=score
                    winners=list(cv)
                )
                (score>0.0 && abs(score-best)<=1.0e-9
                    winners=cons(cv winners)
                )
            )
        )

        return(list(
            if(best>=flBlockMatchMin then reverse(winners) else nil)
            best
        ))
    )
)

; True when some endpoint of the groups has its instance-name label in
; that group's layout cells.
procedure(flGroupsFound(groups)
    prog((found)
        foreach(g groups
            when(!found && listp(nth(3 g))
                foreach(scope nth(3 g)
                    when(
                        !found &&
                        flIdentityCount(scope flIdentityNames(cadr(g)))>0

                        found=t
                    )
                )
            )
        )

        return(found)
    )
)

; True when layout path `p` is `h` itself or lies below it.
procedure(flUnderPath(p h)
    prog((n)
        unless(stringp(p) && stringp(h)
            return(nil)
        )

        when(p==h || h=="/" || h==""
            return(t)
        )

        n=strlen(h)+1

        when(strlen(p)>n
            return(substring(p 1 n)==strcat(h "/"))
        )

        return(nil)
    )
)

; True when layout path `p` lies at or below one of the block paths in
; `paths` where the net label was found.
procedure(flUnderLabel(p paths)
    prog((found)
        foreach(h paths
            when(!found && flUnderPath(p h)
                found=t
            )
        )
        return(found)
    )
)

procedure(flMatchText(m)
    if(numberp(m) then sprintf(nil "%.2f" m) else sprintf(nil "%s" m))
)

; Layout match of block schematic `child`; a labeled block needs its
; layout by cell name ("name", or "variant" at the saved level).
procedure(flBlockMatch(child scopes labeled depth)
    prog((match)
        match=flMatchBlocks(child scopes)

        when(
            and(
                labeled
                !or(
                    equal(cadr(match) "name")
                    and(
                        equal(cadr(match) "variant")
                        depth==0
                    )
                )
            )

            match=list(nil cadr(match))
        )

        return(match)
    )
)

; Split endpoints into groups (path pairs instMap scopes match).
; scopes: 'top for the captured level (blocks chosen later from the
; endpoint labels), or the layout masters of this block schematic.
; An endpoint whose instance has no label in the layout is followed into
; its schematic; that block is used only when its layout is found.
; A block endpoint at the saved level (blk_gen, blk_reg) is followed
; whether or not its instance-name label is in the layout: block labels
; are not used. Labeled ones need their layout by cell name ("name" or
; "suffix"); labeled cells deeper down stay as before (standard cells).
procedure(flExpandGroups(netName schCv pairs instMap path depth scopes score
                        @optional innerName)
    prog((keep groups rec inst r child sigName info subPairs sub match
          labeled follow memoKey memo blk dup pass)
        foreach(pair pairs
            ; Time limit: stop here; the caller drops the pin guide.
            when(flSoftTimeUp() return(groups))

            sub=nil
            child=nil
            labeled=nil
            follow=nil
            dup=nil

            ; Pass-through cells (netcon, wire_ models) have no layout:
            ; not an endpoint to mark.
            rec=assoc(car(pair) instMap)
            pass=and(
                rec
                flNetconRule(car(errset(cadr(rec)~>cellName nil)))
            )

            when(and(!pass depth<flSchDescendLimit)
                rec=assoc(car(pair) instMap)
                inst=if(rec then cadr(rec) else nil)
                labeled=flLabelKnown(car(pair))

                ; Labeled: only a block at the saved level (depth 0).
                follow=or(
                    !labeled
                    and(
                        depth==0
                        inst
                        car(errset(flBlockCellP(inst~>libName inst~>cellName) nil))
                    )
                )
            )

            when(follow
                r=if(inst then errset(flChildSchematic(inst) nil) else nil)
                child=if(r then car(r) else nil)

                when(child==schCv child=nil)

                when(child
                    ; Same block and pin from the same parent layout already
                    ; done on another path of this target: 'found (marked
                    ; once, at every placement), 'none (endpoint kept here)
                    ; or 'skip (block not in this layout).
                    memoKey=list(cadr(pair) scopes depth labeled)
                    memo=cadr(assoc(memoKey flGroupMemo[child]))
                    blk=child
                    match=nil

                    cond(
                        (memo=='found
                            dup=t
                        )
                        (memo=='none
                            child=nil
                        )
                        (memo=='skip
                            match=flBlockMatch(child scopes labeled depth)
                        )
                        (t
                            sigName=flTermSignal(child cadr(pair))
                            subPairs=nil

                            when(sigName
                                info=flEndpointInfo(child sigName nil)
                                subPairs=car(info)
                            )

                            if(!subPairs then
                                child=nil
                            else
                                match=flBlockMatch(child scopes labeled depth)

                                when(car(match)
                                    sub=flExpandGroups(
                                        netName
                                        child
                                        subPairs
                                        flSchInstMap(child subPairs)
                                        flJoin(path car(pair))
                                        depth+1
                                        car(match)
                                        cadr(match)
                                        sigName
                                    )

                                    ; Layout found but none of its endpoints
                                    ; is labeled there (e.g. a standard
                                    ; cell): keep the endpoint.
                                    unless(flGroupsFound(sub)
                                        sub=nil
                                        child=nil
                                    )
                                )
                            )

                            unless(flTimeStopped
                                flGroupMemo[blk]=cons(
                                    list(
                                        memoKey
                                        cond(
                                            (sub 'found)
                                            (child 'skip)
                                            (t 'none)
                                        )
                                    )
                                    flGroupMemo[blk]
                                )
                            )
                        )
                    )

                    ; Labeled block not followed in BOTTOM: keep it at this
                    ; level as before. CURRENT: skipped (not in this cell).
                    when(!sub && child && !dup && labeled && flBottomMode
                        child=nil
                    )

                    ; Not a block (a cell made of devices only, e.g.
                    ; bitcell): when its layout is not entered, keep the
                    ; endpoint here; its pin is then found by cell name.
                    when(
                        and(
                            !sub
                            child
                            !dup
                            !car(errset(flBlockCellP(child~>libName child~>cellName) nil))
                        )

                        child=nil
                    )

                    ; CURRENT: a block placed directly in the edit cell with
                    ; the pin label at its top level is kept here too.
                    when(
                        and(
                            !sub
                            child
                            !dup
                            !flBottomMode
                            flCurrentBlockPins
                            car(errset(flBlockPinHere(inst cadr(pair)) nil))
                        )

                        child=nil
                    )

                    when(!sub && child && !dup && !flBottomMode &&
                         car(errset(flBlockCellP(child~>libName child~>cellName) nil))
                        flBlockSkips=flBlockSkips+1
                    )

                    cond(
                        (sub
                            flDetail(sprintf(nil
                                "[PIN-FIND] DESCEND net=%L %s pin=%L -> %s net=%L endpoints=%d match=%s"
                                netName
                                flJoin(path car(pair))
                                cadr(pair)
                                child~>cellName
                                sigName
                                length(subPairs)
                                flMatchText(cadr(match))
                            ))
                        )
                        (child && !dup
                            unless(member(child~>cellName flSkipNames)
                                flSkipNames=append(flSkipNames list(child~>cellName))
                            )

                            flNote(sprintf(nil
                                if(flBottomMode then
                                    "[PIN-FIND] SKIP net=%L %s pin=%L: block %s is not in this layout (best label match %s)"
                                else
                                    "[PIN-FIND] SKIP net=%L %s pin=%L: block %s is not the edit cell; use CURRENT TO BOTTOM (best label match %s)"
                                )
                                netName
                                flJoin(path car(pair))
                                cadr(pair)
                                child~>cellName
                                flMatchText(cadr(match))
                            ) t)
                        )
                    )
                )
            )

            cond(
                (pass
                    flDetail(sprintf(nil
                        "[PIN-FIND] PASS-THROUGH net=%L %s pin=%L: no layout, not marked"
                        netName flJoin(path car(pair)) cadr(pair)
                    ))
                )
                (sub
                    groups=append(groups sub)
                )
                (child
                    nil
                )
                (t
                    keep=cons(pair keep)
                )
            )
        )

        when(keep
            groups=cons(
                list(path reverse(keep) instMap scopes score innerName)
                groups
            )
        )

        return(groups)
    )
)

procedure(flViaText(path score)
    cond(
        (path=="/" || path=="" "")
        (score sprintf(nil " via=%s match=%s" path flMatchText(score)))
        (t sprintf(nil " via=%s" path))
    )
)

; True when a chosen block lies below the edit cell.
procedure(flSubScopeP(cv)
    prog((found)
        foreach(scope flScopeSet
            when(scope!=cv found=t)
        )
        return(found)
    )
)

; Layout masters that may be the cell of an instance target.
; cellInfo is (cellName isBlock). Same cell name first; for a block also
; "<cell>_<suffix>" (blk_gen -> blk_gen_temp).
procedure(flCellMatches(cellInfo)
    prog((match)
        match=flCellNameMatch(car(cellInfo) flMasters cadr(cellInfo))
        flVariantNote(car(cellInfo) match)
        return(car(match))
    )
)

; Placement mark: the instance outline with an X, plus the guide line.
; bb is in edit-cell coordinates.
procedure(flMarkBox(hs bb)
    prog((b x1 y1 x2 y2 origin)
        b=flDisplayBBox(bb)
        unless(b return(nil))

        x1=caar(b)
        y1=cadar(b)
        x2=caadr(b)
        y2=cadadr(b)
        origin=flDisplayPoint(0:0)

        geAddHilightLine(hs list(list(x1 y1) list(x2 y1)))
        geAddHilightLine(hs list(list(x2 y1) list(x2 y2)))
        geAddHilightLine(hs list(list(x2 y2) list(x1 y2)))
        geAddHilightLine(hs list(list(x1 y2) list(x1 y1)))
        geAddHilightLine(hs list(list(x1 y1) list(x2 y2)))
        geAddHilightLine(hs list(list(x1 y2) list(x2 y1)))
        geAddHilightLine(hs list(origin flCenter(b)))

        flResultBBox=flUnion(flResultBBox b)
        flMatches=flMatches+1
        return(t)
    )
)

; Box + X drawn once per search for the same area (bits of one iterated
; instance share the same blocks). Returns t when the area is marked.
procedure(flMarkBoxOnce(hs bb)
    prog((key)
        unless(boundp('flBoxSeen) && tablep(flBoxSeen)
            flBoxSeen=makeTable('flBoxSeen nil)
        )

        key=sprintf(nil "%L" bb)
        when(flBoxSeen[key] return(t))

        when(flMarkBox(hs bb)
            flBoxSeen[key]=t
            return(t)
        )

        return(nil)
    )
)

; Plain box (no X, no guide line), e.g. one mosaic element.
; bb is in edit-cell coordinates.
procedure(flMarkRect(hs bb)
    prog((b x1 y1 x2 y2)
        b=flDisplayBBox(bb)
        unless(b return(nil))

        x1=caar(b)
        y1=cadar(b)
        x2=caadr(b)
        y2=cadadr(b)

        geAddHilightLine(hs list(list(x1 y1) list(x2 y1)))
        geAddHilightLine(hs list(list(x2 y1) list(x2 y2)))
        geAddHilightLine(hs list(list(x2 y2) list(x1 y2)))
        geAddHilightLine(hs list(list(x1 y2) list(x1 y1)))

        flResultBBox=flUnion(flResultBBox b)
        flMatches=flMatches+1
        return(b)
    )
)

; Guide line from the origin to the center of bb (edit-cell coordinates).
procedure(flMarkGuide(hs bb)
    prog((b)
        b=flDisplayBBox(bb)
        unless(b return(nil))
        geAddHilightLine(hs list(flDisplayPoint(0:0) flCenter(b)))
        return(t)
    )
)

; Instance target with no instance-name label in the layout.
; Edit cell: the instances of the matching cell are selected (no mark);
; the CIW shows Name, Library and Cell. BOTTOM: placements below the edit cell
; get a box + X. Return the number of hits.
; Layout master `master` is a bundle of one of the target cells: named
; <cell>_x<N> (unit_io_x2) or <cell>x<N> (bitcellx2) and holding that
; cell directly. Returns the target master, or nil.
procedure(flBundleOf(master cells)
    prog((name found prefix rest)
        name=car(errset(master~>cellName nil))
        unless(stringp(name) return(nil))

        foreach(t0 cells
            foreach(sep list("_x" "x")
                unless(found
                    prefix=strcat(t0~>cellName sep)

                    when(
                        strlen(name)>strlen(prefix) &&
                        substring(name 1 strlen(prefix))==prefix

                        rest=substring(name strlen(prefix)+1)

                        when(
                            rexMatchp("^[0-9]+$" rest) &&
                            exists(rec flChildList(master) cadr(rec)==t0)

                            found=t0
                        )
                    )
                )
            )
        )

        return(found)
    )
)

procedure(flFindCellTarget(cv name cellInfo hs occurrences)
    prog((cells hits selected boxed bb info mosaics elems xy row col tr
          all held inner bundles bundleName ball)
        cells=flCellMatches(cellInfo)
        hits=0
        boxed=0
        mosaics=0
        elems=0
        inner=0
        bundles=0

        unless(cells return(0))

        foreach(inst cv~>instances
            when(inst~>objType=="inst" && member(inst~>master cells)
                flSelect(inst)
                flCellSelects=flCellSelects+1
                unless(member(inst flCellSelected)
                    flCellSelected=cons(inst flCellSelected)
                )
                flResultBBox=flUnion(
                    flResultBBox
                    flDisplayBBox(inst~>bBox)
                )
                selected=cons(inst selected)
                hits=hits+1

                flNote(sprintf(nil
                    "[S2L] %s: no instance-name label; selected Name=%s Library=%s Cell=%s"
                    name inst~>name inst~>libName inst~>cellName
                ))
            )
        )

        ; Mosaic of the cell in the edit cell: the whole mosaic is selected
        ; (which element holds which bit is not known).
        foreach(m cv~>mosaics
            info=flMosaicInfo(m)

            when(info && member(car(info) cells)
                flSelect(m)
                flCellSelects=flCellSelects+1
                unless(member(m flCellSelected)
                    flCellSelected=cons(m flCellSelected)
                )
                flResultBBox=flUnion(
                    flResultBBox
                    flDisplayBBox(m~>bBox)
                )
                selected=cons(m selected)
                hits=hits+1

                flNote(sprintf(nil
                    "[S2L] %s: no instance-name label; selected mosaic Name=%s Library=%s Cell=%s (%dx%d, bit order not known)"
                    name nth(7 info) car(info)~>libName car(info)~>cellName
                    nth(3 info) nth(4 info)
                ))
            )
        )

        ; Bundle (<cell>_x<N>) in the edit cell: selected as the cell.
        foreach(inst cv~>instances
            held=if(inst~>objType=="inst" then
                flBundleOf(inst~>master cells)
            else
                nil
            )

            when(held
                flSelect(inst)
                flCellSelects=flCellSelects+1
                unless(member(inst flCellSelected)
                    flCellSelected=cons(inst flCellSelected)
                )
                flResultBBox=flUnion(
                    flResultBBox
                    flDisplayBBox(inst~>bBox)
                )
                selected=cons(inst selected)
                hits=hits+1

                flNote(sprintf(nil
                    "[S2L] %s: no instance-name label; selected Name=%s Cell=%s (holds %s, bit order not known)"
                    name inst~>name inst~>cellName held~>cellName
                ))
            )
        )

        foreach(m cv~>mosaics
            info=flMosaicInfo(m)
            held=if(info then flBundleOf(car(info) cells) else nil)

            when(held
                flSelect(m)
                flCellSelects=flCellSelects+1
                unless(member(m flCellSelected)
                    flCellSelected=cons(m flCellSelected)
                )
                flResultBBox=flUnion(
                    flResultBBox
                    flDisplayBBox(m~>bBox)
                )
                selected=cons(m selected)
                hits=hits+1

                flNote(sprintf(nil
                    "[S2L] %s: no instance-name label; selected mosaic Name=%s Cell=%s (%dx%d, holds %s, bit order not known)"
                    name nth(7 info) car(info)~>cellName
                    nth(3 info) nth(4 info) held~>cellName
                ))
            )
        )

        when(length(selected)>1
            flWarn(sprintf(nil
                "[S2L] %s: %d instances of %s - all selected, check which"
                name length(selected) car(cellInfo)
            ))
        )

        when(flBottomMode
            foreach(occ occurrences
                when(nth(3 occ)>0
                    ; Inside a bundle (unit_io_x2): plain box per unit and
                    ; one guide line per bundle.
                    held=flBundleOf(car(occ) cells)
                    ball=nil

                    foreach(rec flChildList(car(occ))
                        when(car(rec)=='inst && member(cadr(rec) cells)
                            bb=flTransformBox(
                                flTransformBox(cadr(rec)~>bBox nth(2 rec))
                                cadr(occ)
                            )

                            if(held then
                                when(flMarkBoxOnce(hs bb)
                                    inner=inner+1
                                    hits=hits+1
                                    ball=flUnion(ball bb)
                                )
                            else
                                when(flMarkBoxOnce(hs bb)
                                    boxed=boxed+1
                                    hits=hits+1
                                )
                            )
                        )

                        ; Mosaic placement: a plain box on every element,
                        ; one guide line to the whole mosaic.
                        when(car(rec)=='mosaic && member(cadr(rec) cells)
                            xy=nth(2 rec)
                            all=nil
                            row=0

                            while(row<nth(4 rec)
                                col=0

                                while(col<nth(5 rec)
                                    tr=list(
                                        list(
                                            car(xy)+col*nth(6 rec)
                                            cadr(xy)+row*nth(7 rec)
                                        )
                                        nth(3 rec)
                                        1.0
                                    )

                                    bb=flTransformBox(
                                        flTransformBox(cadr(rec)~>bBox tr)
                                        cadr(occ)
                                    )

                                    when(flMarkBoxOnce(hs bb)
                                        elems=elems+1
                                        hits=hits+1
                                        all=flUnion(all bb)
                                    )

                                    col=col+1
                                )

                                row=row+1
                            )

                            when(all
                                mosaics=mosaics+1
                            )
                        )
                    )

                    when(held && ball
                        bundles=bundles+1
                        bundleName=car(occ)~>cellName
                    )
                )
            )

            when(bundles>0
                flNote(sprintf(nil
                    "[S2L] %s: no instance-name label; %d %s in %d %s below this cell marked with box + X (bit order not known)"
                    name inner flCellListText(cells) bundles bundleName
                ))
            )

            when(mosaics>0
                flNote(sprintf(nil
                    "[S2L] %s: no instance-name label; %d mosaic placement(s) of %s below this cell, %d elements marked with box + X (bit order not known)"
                    name mosaics flCellListText(cells) elems
                ))
            )

            when(boxed>0
                flNote(sprintf(nil
                    "[S2L] %s: no instance-name label; %d placement(s) of %s below this cell marked with box + X"
                    name boxed flCellListText(cells)
                ))
            )
        )

        when(hits==0 && !flBottomMode
            flCellBelow=flCellListText(cells)

            flNote(sprintf(nil
                "[S2L] %s: cell %s is below this cell; use CURRENT TO BOTTOM"
                name flCellBelow
            ) t)
        )

        return(hits)
    )
)

; Layout masters named like the schematic cell the targets were saved in
; (same name first, else "<cell>_<suffix>").
procedure(flSourceCellMasters()
    prog((match)
        match=flCellNameMatch(
            flSourceCell
            flMasters
            car(errset(flBlockCellP(flSourceLib flSourceCell) nil))
        )
        flVariantNote(flSourceCell match)
        return(car(match))
    )
)

procedure(flSearchLayout(cv)
    prog((palette infos info occurrences index hs name kind pairs
          missingReason labelHits flLabelPaths matched targetHits point
          alertBefore marksBefore skipsBefore skipFlags skipFlag
          names ran groups choice hit
          gPath gPairs gScopes gReason gScore gInner innerHits srcLabeled
          scopesBefore occByMaster)

        palette=flPalette(cv)
        unless(palette
            error("Finder: no usable highlight layer.\n")
        )

        when(length(palette)<2
            flNote(
                "[FINDER] Only one distinct highlight color is available; targets are told apart by marker size."
            )
        )

        ; Phase 1: unique layout masters (both modes: blocks reached through
        ; the schematic may lie below the edit cell). CURRENT does not report
        ; hierarchy notes from this collection.
        flCollectMasters(cv 0 nil)

        ; BOTTOM: layout of the schematic cell the names were saved in.
        flSourceMasters=if(flBottomMode then flSourceCellMasters() else nil)

        foreach(m flSourceMasters
            unless(member(m flScopeSet)
                flScopeSet=cons(m flScopeSet)
            )
        )

        unless(flBottomMode
            flUnsupported=0
            flTraversalLimited=nil
        )

        scopesBefore=flScopeSet

        ; Phase 2: block decision per target, before expansion.
        foreach(target flSchTargets
            flNameTable[cadr(target)]=t
            info=nil
            skipsBefore=flBlockSkips
            flSkipNames=nil

            when(
                car(target)!='inst &&
                flFindMissingByPins &&
                caddr(target) &&
                !nth(3 target) &&
                !flTimeStopped

                ; Repeated block paths are expanded once per target.
                flGroupMemo=makeTable('flGroupMemo nil)

                groups=flExpandGroups(
                    cadr(target) nil caddr(target)
                    flSchInstances "/" 0 'top nil
                )

                ; info: list of (path pairs instMap scopes reason score)
                foreach(g groups
                    choice=if(nth(3 g)=='top then
                        flChooseScopes(cv cadr(g))
                    else
                        list(nth(3 g) nil)
                    )

                    info=cons(
                        list(
                            car(g) cadr(g) caddr(g)
                            car(choice) cadr(choice) nth(4 g) nth(5 g)
                        )
                        info
                    )

                    foreach(scope car(choice)
                        unless(member(scope flScopeSet)
                            flScopeSet=cons(scope flScopeSet)
                        )
                    )
                )

                info=reverse(info)
            )

            ; Instance target without any instance-name label: the cells
            ; that may be it are searched below the edit cell (BOTTOM).
            when(
                car(target)=='inst &&
                flBottomMode &&
                flSelectCellByName &&
                nth(4 target) &&
                !flLabelKnown(cadr(target))

                foreach(m flCellMatches(nth(4 target))
                    unless(member(m flCellTargets)
                        flCellTargets=cons(m flCellTargets)
                    )
                )
            )

            infos=cons(info infos)
            skipFlags=cons(flSkipNames skipFlags)
        )

        infos=reverse(infos)
        skipFlags=reverse(skipFlags)

        ; Time limit reached in the pin guide: no terminal guidance at all
        ; (a partial one would mislead); net labels are still marked.
        when(flTimeStopped
            infos=mapcar(lambda((x) nil) infos)
            flScopeSet=scopesBefore
        )

        ; Phase 3: placements that can hold a result.
        if(flBottomMode || flSubScopeP(cv) then
            flExpandOccurrences(cv list(0:0 "R0" 1.0) "/" 0)
        else
            flVisits=1
            flOccurrences=list(list(cv list(0:0 "R0" 1.0) "/" 0))
        )

        occurrences=reverse(flOccurrences)
        index=0

        ; Placements per layout master, for the block (pin guide) loops.
        occByMaster=makeTable('flOccByMaster nil)

        foreach(occ flOccurrences
            occByMaster[car(occ)]=cons(occ occByMaster[car(occ)])
        )

        foreach(target flSchTargets
            kind=car(target)
            name=cadr(target)
            pairs=caddr(target)
            missingReason=nth(3 target)
            info=car(infos)
            infos=cdr(infos)
            alertBefore=flAlertCount+flSoftCount
            marksBefore=flMatches+flCellSelects
            skipsBefore=flBlockSkips
            skipFlag=car(skipFlags)
            skipFlags=cdr(skipFlags)
            flSkipNames=skipFlag
            flCellBelow=nil

            flMarkScale=if(length(palette)>1 then 1.0 else 1.0+0.5*mod(index 4))

            hs=flHilight(
                flDisplayCV
                nth(mod(index length(palette)) palette)
                'S2L
            )

            unless(hs
                error("Finder: highlight creation failed.\n")
            )

            labelHits=nil
            flLabelPaths=nil
            srcLabeled=nil
            targetHits=0

            foreach(occ occurrences
                flHardTimeCheck()
                matched=nil

                ; CURRENT: net labels and instance targets in the edit cell only.
                ; BOTTOM: every label with the name, anywhere below.
                foreach(label
                    if(flBottomMode || nth(3 occ)==0 then
                        car(flLayoutIndex(car(occ)))
                    else
                        nil
                    )

                    when(label~>theLabel==name
                        point=dbTransformPoint(
                            label~>xy cadr(occ)
                        )

                        flMark(
                            hs
                            point
                            dbTransformBBox(
                                label~>bBox cadr(occ)
                            )
                        )

                        when(nth(3 occ)==0
                            flSelect(label)
                        )

                        targetHits=targetHits+1
                        matched=t
                    )
                )

                when(matched
                    unless(member(car(occ) labelHits)
                        labelHits=cons(
                            car(occ) labelHits
                        )
                    )

                    ; Label inside a block: no terminal marks anywhere in
                    ; that block (including blocks nested in it).
                    when(nth(3 occ)>0
                        flLabelPaths=cons(nth(2 occ) flLabelPaths)
                    )

                    ; Label in the saved cell's layout: its own endpoints
                    ; (not those of blocks below it) get no terminal marks.
                    when(member(car(occ) flSourceMasters)
                        srcLabeled=t
                    )
                )

                when(!matched && kind=='inst && !flBottomMode && nth(3 occ)==0
                    foreach(inst cv~>instances
                        when(
                            inst~>objType=="inst" &&
                            inst~>name==name

                            flMark(
                                hs inst~>xy inst~>bBox
                            )
                            flSelect(inst)
                            targetHits=targetHits+1
                        )
                    )
                )
            )

            ; Instance target without an instance-name label: the layout
            ; instance of the same cell (selected, or box + X below).
            when(
                kind=='inst &&
                targetHits==0 &&
                flSelectCellByName &&
                nth(4 target)

                targetHits=flFindCellTarget(
                    cv name nth(4 target) hs occurrences
                )
            )

            ; A net label inside a block replaces terminal guidance there.
            when(kind!='inst && flFindMissingByPins
                if(pairs && !missingReason then
                    foreach(g info
                        gPath=car(g)
                        gPairs=cadr(g)
                        flCurrentSchInsts=caddr(g)
                        gScopes=nth(3 g)
                        gReason=nth(4 g)
                        gScore=nth(5 g)
                        gInner=nth(6 g)

                        ; Inner name of the net in this block (top_SIGRD
                        ; outside, SIGRD inside); nil when it is the same.
                        when(gInner==name gInner=nil)

                        ; Saved cell's own endpoints, net label found there.
                        when(srcLabeled && gPath=="/"
                            gScopes=nil
                            gReason=nil
                        )

                        if(gScopes then
                            names=flIdentityNames(gPairs)
                            ran=nil

                            foreach(scope gScopes
                                unless(member(scope labelHits)
                                    hit=nil

                                    foreach(occ occByMaster[scope]
                                        when(
                                            !flUnderLabel(nth(2 occ) flLabelPaths) &&
                                            !flSoftTimeUp()

                                            unless(hit
                                                hit=t
                                                ran=cons(scope ran)

                                                flDetail(sprintf(nil
                                                    "[PIN-FIND] BLOCK net=%L layout=%L instanceLabels=%d/%d%s"
                                                    name
                                                    scope~>cellName
                                                    flIdentityCount(scope names)
                                                    length(names)
                                                    flViaText(gPath gScore)
                                                ))
                                            )

                                            ; A label with the inner net name in
                                            ; this block is the mark; else terminals.
                                            innerHits=if(gInner then
                                                flMarkInnerLabels(occ gInner hs)
                                            else
                                                0
                                            )

                                            if(innerHits>0 then
                                                targetHits=targetHits+innerHits

                                                when(nth(3 occ)>0
                                                    flLabelPaths=cons(nth(2 occ) flLabelPaths)
                                                )

                                                flDetail(sprintf(nil
                                                    "[PIN-FIND] INNER LABEL net=%L as %L in %s; terminals not marked"
                                                    name gInner nth(2 occ)
                                                ))
                                            else
                                                flMarkRequiredPins(
                                                    occ name gPairs hs
                                                )
                                            )
                                        )
                                    )
                                )
                            )

                            when(length(ran)>1
                                flWarn(sprintf(nil
                                    "[S2L] %s: found in several blocks (%s) - all marked"
                                    name
                                    flCellListText(reverse(ran))
                                ))
                            )
                        else
                            when(targetHits==0
                                flScopeProblems=flScopeProblems+1

                                flSoftAlert(sprintf(nil
                                    "[S2L] %s: block layout not found (%s)"
                                    name
                                    gReason
                                ))
                            )
                        )
                    )
                else
                    when(targetHits==0
                        flScopeProblems=flScopeProblems+1

                        flSoftAlert(sprintf(nil
                            "[S2L] %s: no connection data (%s)"
                            name
                            missingReason ||
                                "No instance terminals on this signal"
                        ))
                    )
                )
            )

            when(kind=='inst && targetHits==0
                flSoftAlert(
                    if(flCellBelow then
                        sprintf(nil
                            "[S2L] %s: not in this cell (inside %s). Use CURRENT TO BOTTOM."
                            name flCellBelow
                        )
                    else
                        sprintf(nil "[S2L] %s: not found" name)
                    )
                )
            )

            ; Some pins were skipped (inside a block) while others were
            ; marked: say so in the CIW.
            when(
                !flBottomMode &&
                flSkipNames &&
                flMatches+flCellSelects>marksBefore

                flNote(sprintf(nil
                    "[S2L] %s: pins inside %s not marked in CURRENT - use CURRENT TO BOTTOM"
                    name
                    flNameListText(flSkipNames)
                ))
            )

            when(flMatches+flCellSelects==marksBefore
                flZeroTargets=flZeroTargets+1

                when(
                    flAlertCount+flSoftCount==alertBefore &&
                    !and(flTimeStopped kind!='inst)

                    flSoftAlert(
                        if(flSkipNames then
                            sprintf(nil
                                "[S2L] %s: not in this cell (inside %s). Use CURRENT TO BOTTOM."
                                name
                                flNameListText(flSkipNames)
                            )
                        else
                            sprintf(nil
                                "[S2L] %s: not found"
                                name
                            )
                        )
                    )
                )
            )

            index=index+1
        )

        ; Blocks found by cell name: clear the layout selection and keep
        ; only those blocks selected.
        when(flCellSelected
            unless(errset(geDeselectAll(flSearchWindow) nil)
                errset(geDeselectAllFig(cv) nil)
            )

            foreach(fig flCellSelected
                errset(geSelectFig(fig) nil)
            )

            flSelLabelCount=0
            flSelInstCount=length(flCellSelected)
        )

        return(t)
    )
)

procedure(flProbe(win path isNet index)
    prog((r probe offset lpp count key order)
        ; One probe per net / instance path in a search.
        key=strcat(if(isNet then "N:" else "I:") path)
        when(flProbeSeen && flProbeSeen[key] return(t))

        order=if(flProbeOrder then flProbeOrder else flProbeLPPs)
        count=length(order)
        offset=0

        while(offset<count && !probe
            lpp=nth(
                mod(index+offset count)
                order
            )

            r=if(isNet then
                errset(
                    geAddNetProbe(win lpp path)
                    nil
                )
            else
                errset(
                    geAddInstProbe(win lpp path)
                    nil
                )
            )

            when(r && car(r)
                probe=car(r)
            )

            offset=offset+1
        )

        if(probe then
            when(isNet
                errset(
                    probe~>probeDisplayStyle="flight"
                    nil
                )
            )

            flProbeRecords=cons(
                list('L2S win probe)
                flProbeRecords
            )
            flMatches=flMatches+1

            when(flProbeSeen
                flProbeSeen[key]=t
            )
        else
            flSoftAlert(sprintf(nil
                "[L2S] %s: probe failed"
                path
            ))
        )

        return(probe)
    )
)

procedure(flTextHilight(cv win index)
    prog((display packet color packetName hs r)
        display=drGetDisplay("display")
        unless(display return(nil))

        packet=drFindPacket(
            display
            if(flProbeOrder then
                car(nth(mod(index length(flProbeOrder)) flProbeOrder))
            else
                sprintf(nil "y%d" mod(index 10))
            )
        )

        when(packet
            color=nth(5 packet)
            unless(color && drGetColor(display color)
                color=nth(4 packet)
            )
        )

        unless(color && drGetColor(display color)
            return(nil)
        )

        packetName=sprintf(
            nil "flTextPacket%d" index
        )

        r=errset(
            geCreatePacket(
                win packetName "solid" "solid"
                color color 4 nil
            )
            nil
        )
        unless(r return(nil))

        hs=geCreateHilightSet(cv packetName)

        when(hs
            hs~>enable=t
            flHilightRecords=cons(
                list('L2S hs)
                flHilightRecords
            )
        )

        return(hs)
    )
)

procedure(flSignalZoom(cv name ownerBBox path)
    prog((info)
        if(ownerBBox then
            flResultBBox=flUnion(
                flResultBBox ownerBBox
            )
        else
            foreach(net cv~>nets
                when(flContains(net~>name name)
                    foreach(fig net~>figs
                        flResultBBox=flUnion(
                            flResultBBox fig~>bBox
                        )
                    )
                )
            )
        )

        info=flEndpointInfo(cv name)

        foreach(pair car(info)
            flDetail(sprintf(nil
                "[L2S] CONNECT net=%L instance=%s pin=%s"
                name
                flJoin(path car(pair))
                cadr(pair)
            ))

            unless(ownerBBox
                foreach(inst cv~>instances
                    when(flContains(inst~>name car(pair))
                        flResultBBox=flUnion(
                            flResultBBox inst~>bBox
                        )
                    )
                )
            )
        )

        return(t)
    )
)

procedure(flChildSchematic(inst)
    prog((master key cached child r)
        master=inst~>master
        unless(master return(nil))

        when(master~>cellViewType=="schematic"
            return(master)
        )

        key=list(
            master~>libName
            master~>cellName
            flSchViewName
        )

        cached=assoc(key flViewCache)
        when(cached return(cadr(cached)))

        when(ddGetObj(car(key) cadr(key) caddr(key))
            r=errset(
                dbOpenCellViewByType(
                    car(key) cadr(key) caddr(key) "" "r"
                )
                nil
            )

            if(r && car(r) then
                child=car(r)
                flOpenedViews=cons(
                    child flOpenedViews
                )
            else
                flNote(sprintf(nil
                    "[L2S] Cannot open %s/%s/%s"
                    car(key) cadr(key) caddr(key)
                ) t)
            )
        )

        flViewCache=cons(
            list(key child)
            flViewCache
        )

        return(child)
    )
)

procedure(flMarkFound(name)
    unless(member(name flFoundNames)
        flFoundNames=cons(name flFoundNames)
    )
    t
)

; ---- netcon: two nets with different names shorted by a cell ----
; Nets connected to `name` through netcon instances in cv. Each member of
; an iterated netcon (IX1<127:0>) joins the same bit position of its
; two terminals' nets: OUT BUSA<0> <-> IN IBUSB<2>.
; Rule for a cell: nil (not a netcon cell), t (any terminal pair) or the
; two terminal names that are passed through.
procedure(flNetconRule(cellName)
    prog((rule n)
        foreach(e flNetconCells
            cond(
                (rule nil)
                (stringp(e)
                    when(e==cellName rule=t)
                )
                (listp(e)
                    when(car(e)==cellName rule=cdr(e))
                )
            )
        )

        ; Name prefix (wire_model2, ...): the terminals are chosen per
        ; instance (flNetconInstRule).
        when(!rule && stringp(cellName) && listp(flNetconPrefixes)
            foreach(p flNetconPrefixes
                n=strlen(p)

                when(
                    and(
                        !rule
                        strlen(cellName)>n
                        substring(cellName 1 n)==p
                    )

                    rule='auto
                )
            )
        )

        return(rule)
    )
)

; Rule for one instance: as flNetconRule; a prefix cell passes N1 <-> N2
; when it has both, else its two terminals when it has exactly two.
procedure(flNetconInstRule(inst)
    prog((rule names)
        rule=flNetconRule(car(errset(inst~>cellName nil)))
        unless(rule=='auto return(rule))

        names=car(errset(inst~>master~>terminals~>name nil))

        cond(
            (and(member("N1" names) member("N2" names))
                return(list("N1" "N2"))
            )
            (length(names)==2
                return(t)
            )
        )

        flNote(sprintf(nil
            "[L2S] %s (%s): pass-through terminals not known, not followed"
            car(errset(inst~>name nil)) car(errset(inst~>cellName nil))
        ) t)

        return(nil)
    )
)

; True when terminals a -> b are passed through under rule.
procedure(flNetconPairP(rule a b)
    prog(()
        when(rule==t return(t))
        unless(listp(rule) return(nil))

        return(
            or(
                and(a==car(rule) b==cadr(rule))
                and(a==cadr(rule) b==car(rule))
            )
        )
    )
)

procedure(flNetconPartners(cv name)
    prog((r sig out it pos inst width owidth names p rule)
        r=errset(dbFindSigByName(cv name) nil)
        sig=if(r then car(r) else nil)
        unless(sig return(nil))

        r=errset(sig~>memInstTerms nil)

        foreach(rec if(r then car(r) else nil)
            it=car(rec)
            pos=cadr(rec)
            inst=car(errset(it~>inst nil))

            rule=if(inst then flNetconInstRule(inst) else nil)

            when(
                inst &&
                numberp(pos) &&
                rule

                width=car(errset(dbGetNameNumBit(it~>name) nil))

                foreach(other inst~>instTerms
                    when(
                        other!=it &&
                        numberp(width) && width>0 &&
                        flNetconPairP(rule it~>name other~>name)

                        owidth=car(errset(dbGetNameNumBit(other~>name) nil))
                        names=flExpand(flNetName(other))

                        ; Same instance member and same bit on the other side.
                        when(numberp(owidth) && owidth==width && names
                            p=nth(pos names)

                            when(stringp(p) && p!=name && !member(p out)
                                out=cons(p out)
                            )
                        )
                    )
                )
            )
        )

        return(reverse(out))
    )
)

; ---- L2S connectivity trace ----
; From a found net, follow the same signal under other names:
;   netcon / wire_couple   same cell (both modes)
;   DOWN  into a block cell by pin bit position (BOTTOM): iBUSB<6> ->
;         Imain1 pin BUSB<255:0> bit 6 -> BUSB<6> inside, and on
;         through the block instance that holds that bit (unit_iox8 #0).
;   UP    from a pin of the cell to the parent net (BOTTOM, only when the
;         cell was entered by descend; flTraceUpLevels levels).
; Every net is probed once in the target's color; at most flTraceMaxNets.

; Number of instance levels in a path ("/" -> 0, "/I5/I7" -> 2).
procedure(flPathDepth(path)
    length(parseString(path "/"))
)

; Window top cellview (the cell the user descended from).
procedure(flWindowTop(win)
    prog((r)
        r=errset(geGetTopLevelCellView(win) nil)
        when(r && car(r) return(car(r)))
        r=errset(win~>topCellView nil)
        when(r && car(r) return(car(r)))
        return(nil)
    )
)

; Instance in cv whose (expanded) name holds member `elem`.
; Return (inst memberIndex) or nil.
procedure(flFindMember(cv elem)
    prog((found names i)
        foreach(inst cv~>instances
            unless(found
                cond(
                    (inst~>name==elem
                        found=list(inst 0)
                    )
                    (t
                        names=flExpand(inst~>name)
                        i=0

                        foreach(n names
                            when(!found && n==elem
                                found=list(inst i)
                            )
                            i=i+1
                        )
                    )
                )
            )
        )

        return(found)
    )
)

; Parent of the cell at `path` in the window hierarchy.
; Return (parentCv parentPath inst memberIndex) or nil.
procedure(flParentOf(win path)
    prog((elems top cur hit parentPath r)
        elems=parseString(path "/")
        unless(elems return(nil))

        top=flWindowTop(win)
        unless(top return(nil))

        cur=top
        parentPath="/"

        foreach(e reverse(cdr(reverse(elems)))
            when(cur
                hit=flFindMember(cur e)
                r=if(hit then errset(flChildSchematic(car(hit)) nil) else nil)
                cur=if(r then car(r) else nil)
                parentPath=flJoin(parentPath e)
            )
        )

        unless(cur return(nil))

        hit=flFindMember(cur car(last(elems)))
        unless(hit return(nil))

        return(list(cur parentPath car(hit) cadr(hit)))
    )
)

; Net inside block schematic `child` on terminal `termName`, bit `bit`.
procedure(flTermMemberNet(child termName bit)
    prog((names name)
        foreach(term child~>terminals
            when(!names && term~>name==termName
                names=flExpand(flNetName(term) || termName)
            )
        )

        unless(names
            names=flExpand(termName)
        )

        name=if(names then nth(bit names) else nil)
        return(if(stringp(name) then name else nil))
    )
)

; DOWN: (childCv childPath innerNet inst) for every block-cell instance
; on net `name` in cv.
procedure(flTraceDown(cv path name)
    prog((r sig out it pos inst width child m im bit inner)
        r=errset(dbFindSigByName(cv name) nil)
        sig=if(r then car(r) else nil)
        unless(sig return(nil))

        r=errset(sig~>memInstTerms nil)

        foreach(rec if(r then car(r) else nil)
            it=car(rec)
            pos=cadr(rec)
            inst=car(errset(it~>inst nil))

            when(
                inst &&
                numberp(pos) &&
                !flPinSymbolP(inst) &&
                !flNetconRule(car(errset(inst~>cellName nil))) &&
                car(errset(flBlockCellP(inst~>libName inst~>cellName) nil))

                r=errset(flChildSchematic(inst) nil)
                child=if(r then car(r) else nil)
                width=car(errset(dbGetNameNumBit(it~>name) nil))

                when(child && numberp(width) && width>0
                    m=fix(pos/width)
                    bit=mod(pos width)
                    im=car(errset(dbGetMemName(inst~>name m) nil)) || inst~>name
                    inner=flTermMemberNet(child it~>name bit)

                    when(inner
                        out=cons(list(child flJoin(path im) inner inst) out)
                    )
                )
            )
        )

        return(reverse(out))
    )
)

; UP: (parentCv parentPath parentNet) for net `name` when it is a pin of
; the cell at `path`.
procedure(flTraceUp(win cv path name)
    prog((r sig parent pcv ppath inst m out term idx width it names p)
        when(path=="/" || path=="" return(nil))

        r=errset(dbFindSigByName(cv name) nil)
        sig=if(r then car(r) else nil)
        unless(sig return(nil))

        r=errset(sig~>memTerms nil)
        unless(r && car(r) return(nil))

        parent=flParentOf(win path)
        unless(parent return(nil))

        pcv=nth(0 parent)
        ppath=nth(1 parent)
        inst=nth(2 parent)
        m=nth(3 parent)

        foreach(rec car(r)
            term=car(rec)
            idx=cadr(rec)
            it=nil
            width=car(errset(dbGetNameNumBit(term~>name) nil))

            when(numberp(idx) && numberp(width) && width>0
                foreach(x inst~>instTerms
                    when(x~>name==term~>name
                        it=x
                    )
                )

                when(it
                    names=flExpand(flNetName(it))
                    p=if(names then nth(m*width+idx names) else nil)

                    when(stringp(p)
                        out=cons(list(pcv ppath p) out)
                    )
                )
            )
        )

        return(out)
    )
)

; Probe one traced net. zoom: nil = net shapes (displayed cell),
; a bBox = that area, 'none = no zoom (outside the displayed cell).
procedure(flTraceProbe(win cv path name zoom index)
    when(flProbe(win flJoin(path name) t index)
        if(zoom then
            unless(zoom=='none
                flResultBBox=flUnion(flResultBBox zoom)
            )
        else
            flSignalZoom(cv name nil path)
        )
    )
)

procedure(flTraceNet(cv path name ownerBBox win index)
    prog((queue node ncv npath nname nzoom nup key next zoom minDepth)
        key=strcat(path "|" name)
        when(flTraceSeen[key] return(t))
        flTraceSeen[key]=t

        minDepth=flPathDepth(path)-flTraceUpLevels
        ; Node: (cv path name zoom message canUp). UP is taken only on the
        ; outside chain (start net, nets reached by UP and their netcon
        ; partners), never back up from a net reached by DOWN.
        queue=list(list(cv path name if(ownerBBox then ownerBBox else nil) "" t))

        ; Time limit: stop tracing; nets probed so far stay.
        while(queue && !flSoftTimeUp()
            node=car(queue)
            queue=cdr(queue)
            ncv=nth(0 node)
            npath=nth(1 node)
            nname=nth(2 node)
            nzoom=nth(3 node)
            nup=nth(5 node)
            next=nil

            ; Same cell: netcon / wire_couple.
            foreach(p flNetconPartners(ncv nname)
                next=cons(list(ncv npath p nzoom
                    sprintf(nil "[L2S] NETCON %s = %s (cell %s)"
                        nname p ncv~>cellName
                    )
                    nup
                ) next)
            )

            when(flBottomMode && flTraceDown
                foreach(d flTraceDown(ncv npath nname)
                    ; Zoom: inherited; the block instance when leaving the
                    ; displayed cell; nothing outside it.
                    zoom=nzoom

                    unless(zoom
                        zoom=if(npath==flDisplayPath then
                            car(errset(nth(3 d)~>bBox nil)) || 'none
                        else
                            'none
                        )
                    )

                    ; Back into the displayed cell (from its parent).
                    when(nth(1 d)==flDisplayPath
                        zoom=nil
                    )

                    next=cons(list(nth(0 d) nth(1 d) nth(2 d) zoom
                        sprintf(nil "[L2S] DOWN %s -> %s (cell %s)"
                            nname flJoin(nth(1 d) nth(2 d)) nth(0 d)~>cellName
                        )
                        nil
                    ) next)
                )
            )

            when(
                nup &&
                flBottomMode &&
                flTraceUpLevels>0 &&
                flPathDepth(npath)-1>=minDepth

                foreach(u flTraceUp(win ncv npath nname)
                    next=cons(list(nth(0 u) nth(1 u) nth(2 u)
                        if(nth(1 u)==flDisplayPath then nil else 'none)
                        sprintf(nil "[L2S] UP %s -> %s (cell %s)"
                            nname flJoin(nth(1 u) nth(2 u)) nth(0 u)~>cellName
                        )
                        t
                    ) next)
                )
            )

            foreach(n reverse(next)
                key=strcat(nth(1 n) "|" nth(2 n))

                unless(flTraceSeen[key]
                    flTraceSeen[key]=t

                    if(flTraceCount<flTraceMaxNets then
                        flTraceCount=flTraceCount+1
                        flNote(nth(4 n))
                        flTraceProbe(win nth(0 n) nth(1 n) nth(2 n) nth(3 n) index)
                        queue=append(queue list(n))
                    else
                        unless(flTraceLimited
                            flTraceLimited=t
                            flNote(sprintf(nil
                                "[L2S] Trace stopped at %d nets (flTraceMaxNets)."
                                flTraceMaxNets
                            ))
                        )
                    )
                )
            )
        )

        return(t)
    )
)

; True when schematic cell `cell` (library lib) is the cell of the saved
; layout labels: same name, or the longest name variant (temp_blk_gen,
; blk_gen_u1 -> blk_gen; not blk when blk_gen exists).
procedure(flLaySourceP(cell @optional lib)
    flCellVariantP(cell flLaySourceCell lib)
)

; True when schematic `cv` is, or contains below it, the schematic of the
; saved layout cell. Cached per cell for the run.
procedure(flHasLaySource(cv stack)
    prog((key state result child)
        key=strcat(cv~>libName "/" cv~>cellName)
        state=flLaySourceTable[key]

        when(state=='yes return(t))
        when(state return(nil))

        when(flLaySourceP(cv~>cellName cv~>libName)
            flLaySourceTable[key]='yes
            return(t)
        )

        when(member(key stack) return(nil))
        when(flSoftTimeUp() return(nil))
        flLaySourceTable[key]='pending

        foreach(inst cv~>instances
            when(!result && inst~>objType=="inst" && !flPinSymbolP(inst)
                child=car(errset(flChildSchematic(inst) nil))

                when(child && flHasLaySource(child cons(key stack))
                    result=t
                )
            )
        )

        flLaySourceTable[key]=if(result then 'yes else 'no)
        return(result)
    )
)

; Schematic cells at or below cv, each cell checked once, that hold a net
; named `name`. Return (names count stopped): at most flHintMax names.
procedure(flNetHint(cv name)
    prog((seen stack c key child r names count stopped)
        seen=makeTable('flHintSeen nil)
        stack=list(cv)
        count=0

        while(stack && !stopped
            c=car(stack)
            stack=cdr(stack)

            foreach(inst c~>instances
                when(
                    and(
                        !stopped
                        inst~>objType=="inst"
                        !flPinSymbolP(inst)
                    )

                    key=strcat(inst~>libName "/" inst~>cellName)

                    unless(seen[key]
                        seen[key]=t

                        if(flSoftTimeUp() then
                            stopped=t
                        else
                            child=car(errset(flChildSchematic(inst) nil))

                            when(child && child!=c
                                r=errset(dbFindSigByName(child name) nil)

                                when(r && car(r)
                                    count=count+1

                                    when(count<=flHintMax
                                        names=cons(child~>cellName names)
                                    )
                                )

                                stack=cons(child stack)
                            )
                        )
                    )
                )
            )
        )

        return(list(reverse(names) count stopped))
    )
)

; CIW text for flNetHint: " - net X is in schematic a, b, +2 more".
procedure(flNetHintText(name hint)
    prog((text)
        cond(
            (car(hint)
                text=sprintf(nil " - net %s is in schematic %s%s"
                    name
                    flNameListText(car(hint))
                    if(cadr(hint)>length(car(hint)) then
                        sprintf(nil ", +%d more" cadr(hint)-length(car(hint)))
                    else
                        ""
                    )
                )
            )
            (caddr(hint)
                text=""
            )
            (t
                text=sprintf(nil " - no schematic below has a net %s" name)
            )
        )

        when(caddr(hint)
            text=strcat(text " (hint search stopped at the time limit)")
        )

        return(text)
    )
)

; True when every L2S target was found as a net in the searched cell.
procedure(flAllTopFound()
    prog((all)
        all=t
        foreach(name flLayTargets
            unless(flTopFound[name] all=nil)
        )
        return(all)
    )
)

; L2S: wires of net `name` in schematic cv are added to the selection.
; A bus bit (BUS<0>) whose wires belong to the bus net adds nothing.
procedure(flAddNetSelect(cv name)
    prog((r net added)
        r=errset(dbFindNetByName(cv name) nil)
        net=if(r then car(r) else nil)
        unless(net return(nil))

        r=errset(net~>figs nil)

        foreach(fig if(r then car(r) else nil)
            when(member(fig~>objType list("line" "path"))
                unless(member(fig flCellSelected)
                    flCellSelected=cons(fig flCellSelected)
                    added=t
                )
            )
        )

        when(added
            flSelNets=cons(name flSelNets)
        )

        return(added)
    )
)

; Search by name because the saved layout cell is not below the opened
; cell: the match may be another signal or device, so its path is given.
procedure(flByNameNote(path name)
    when(flByName
        flNote(sprintf(nil
            "[L2S] %s: found by name at %s (label saved in %s layout, which is not below here)"
            name flJoin(path name) flLaySourceCell
        ))
    )
    t
)

procedure(flWalkSchematic(cv path ownerBBox depth stack win)
    prog((key index r sig found hs bb child members unsupported skip)
        ; Time limit: stop walking; nets probed so far stay.
        when(flSoftTimeUp() return(nil))

        when(flVisits>=flMaxVisits || depth>flMaxDepth
            flTraversalLimited=t
            return(nil)
        )

        key=list(cv~>libName cv~>cellName cv~>viewName)

        when(member(key stack)
            flTraversalLimited=t
            return(nil)
        )

        flVisits=flVisits+1
        index=0

        foreach(name flLayTargets
            ; Found in the searched cell (net or instance): lower cells are
            ; reached by the connectivity trace, not by name (same-name
            ; nets or instances there are other signals or devices).
            ; Not in the searched cell: below it only the schematic of the
            ; layout cell the label was saved in (first pass), so same-name
            ; nets of other cells are not used.
            skip=or(
                and(depth==0 flLaySkipTop)
                and(depth>0 flTopFound[name])
                and(depth>0 flLayRestrict !flLaySourceP(cv~>cellName cv~>libName))
            )
            r=if(skip then nil else errset(dbFindSigByName(cv name) nil))
            sig=if(r then car(r) else nil)
            found=skip
            hs=nil

            if(sig then
                found=t
                flMarkFound(name)
                flByNameNote(path name)

                when(and(depth==0 flL2SSelect)
                    flAddNetSelect(cv name)
                )

                when(depth==0
                    flTopFound[name]=t
                )

                when(flProbe(win flJoin(path name) t index)
                    flSignalZoom(
                        cv name ownerBBox path
                    )
                )

                ; Same signal under other names (netcon, blocks, parent),
                ; traced from the searched cell only. Same-name nets found
                ; in lower cells are unrelated nets and are not traced.
                when(
                    and(
                        flFollowNetcons
                        or(depth==0 and(flLayRestrict flLaySourceP(cv~>cellName cv~>libName)))
                    )

                    flTraceNet(cv path name ownerBBox win index)
                )
            else
                foreach(inst cv~>instances
                    when(
                        !found &&
                        !flPinSymbolP(inst) &&
                        flContains(inst~>name name)

                        found=t
                        flMarkFound(name)
                        flByNameNote(path name)

                        when(and(depth==0 flL2SSelect)
                            unless(member(inst flCellSelected)
                                flCellSelected=cons(inst flCellSelected)
                            )
                        )

                        ; Found here: same-name instances in lower cells
                        ; are other devices and are not searched.
                        when(depth==0
                            flTopFound[name]=t
                        )

                        when(
                            flProbe(
                                win flJoin(path name) nil index
                            )

                            bb=ownerBBox || inst~>bBox
                            flResultBBox=flUnion(
                                flResultBBox bb
                            )
                        )
                    )
                )
            )

            unless(found
                foreach(fig cv~>shapes
                    when(flText(fig)==name && fig~>bBox
                        flMarkFound(name)
                        bb=ownerBBox || fig~>bBox
                        flResultBBox=flUnion(
                            flResultBBox bb
                        )

                        if(depth==0 then
                            unless(hs
                                hs=flTextHilight(
                                    cv win index
                                )
                            )

                            if(hs then
                                geAddHilightLine(
                                    hs
                                    list(
                                        0:0
                                        flCenter(fig~>bBox)
                                    )
                                )
                                flMatches=flMatches+1
                            else
                                flSoftAlert(sprintf(nil
                                    "[L2S] Text highlight failed: %L"
                                    name
                                ))
                            )
                        else
                            flWarn(sprintf(nil
                                "[L2S] TEXT ONLY at %s; zoom to ancestor symbol"
                                flJoin(path name)
                            ))
                        )
                    )
                )
            )

            index=index+1
        )

        ; First pass: inside the saved layout cell's schematic the trace has
        ; done the work; elsewhere only cells that contain it are entered.
        when(
            and(
                flBottomMode
                !and(depth==0 flAllTopFound())
                !and(depth>0 flLayRestrict flLaySourceP(cv~>cellName cv~>libName))
            )

            foreach(inst cv~>instances
                if(inst~>objType=="inst" then
                    unless(flPinSymbolP(inst)
                        child=flChildSchematic(inst)

                        when(and(child or(!flLayRestrict flHasLaySource(child nil)))
                            members=flExpand(inst~>name)

                            unless(members
                                flNote(sprintf(nil
                                    "[L2S] Unsupported instance name: %L"
                                    inst~>name
                                ) t)
                            )

                            foreach(memberName members
                                flWalkSchematic(
                                    child
                                    flJoin(path memberName)
                                    ownerBBox || inst~>bBox
                                    depth+1
                                    cons(key stack)
                                    win
                                )
                            )
                        )
                    )
                else
                    unsupported=cons(inst unsupported)
                )
            )

            foreach(m cv~>mosaics
                unless(member(m unsupported)
                    unsupported=cons(m unsupported)
                )
            )

            flUnsupported=flUnsupported+length(unsupported)
        )

        return(t)
    )
)

; Summary window. Modeless, so layout work can go on without closing it.
; It closes by itself after flSummaryCloseSeconds; a new search closes the
; previous one. Modal only as a fallback.
; The ?name symbol of a dialog box holds the box itself.

; serial: close only that window (timer); nil: whichever is open.
; The box is closed exactly as typed in the CIW: hiDBoxOK(<box name>).
procedure(flCloseSummary(@optional serial)
    prog(()
        unless(
            flSummaryOpen && flSummaryBox &&
            (!serial || serial==flSummarySerial)

            return(t)
        )

        flSummaryOpen=nil

        errset(
            evalstring(sprintf(nil "hiDBoxOK(%s)" get_pname(flSummaryBox)))
            nil
        )

        return(t)
    )
)

procedure(flShowSummary(text)
    prog((r name)
        flCloseSummary()

        flSummarySerial=flSummarySerial+1
        name=stringToSymbol(
            sprintf(nil "flFinderSummary%d" flSummarySerial)
        )

        r=errset(
            hiDisplayAppDBox(
                ?name name
                ?dboxBanner "Finder search summary"
                ?dboxText text
                ?dialogType hicWarningDialog
                ?dialogStyle 'modeless
                ?buttonLayout 'Close
            )
            nil
        )

        if(r then
            flSummaryBox=name
            flSummaryOpen=t

            when(flSummaryCloseSeconds>0
                errset(
                    hiRegTimer(
                        sprintf(nil "flCloseSummary(%d)" flSummarySerial)
                        fix(flSummaryCloseSeconds*10)
                    )
                    nil
                )
            )
        else
            printf(
                "[FINDER] Modeless summary window is not available; using a modal one.\n"
            )

            errset(
                hiDisplayAppDBox(
                    ?name 'flFinderWarning
                    ?dboxBanner "Finder search summary"
                    ?dboxText text
                    ?dialogType hicWarningDialog
                    ?buttonLayout 'Close
                )
                nil
            )
        )

        return(t)
    )
)

; " in /I1/I2" for a sub-path, "" for the searched cell.
procedure(flWhere(path)
    if(stringp(path) && path!="/" && path!="" then
        strcat(" in " path)
    else
        ""
    )
)

; "[S2L] text" -> "text" (popup lines).
procedure(flStripTag(message)
    prog((r)
        r=errset(
            if(rexCompile("^\\[[A-Z0-9-]+\\] *") then
                rexReplace(message "" 1)
            else
                message
            )
            nil
        )
        return(if(r && stringp(car(r)) then car(r) else message))
    )
)

procedure(flFinishReport(direction)
    prog((summary pinLine text count shown)
        summary=sprintf(nil
            "[FINDER] mode=%s visits=%d marks=%d warnings=%d notes=%d time=%s"
            flModeName()
            flVisits
            flMatches
            flWarningCount
            length(flNotes)
            flTimeText()
        )

        if(flVerbose then
            printf("%s\n" summary)
        else
            printf(
                "[%s] mode=%s; %s%s%s%s\n"
                if(direction=='S2L then "S2L" else "L2S")
                flModeName()
                if(flSelLabelCount>0 then
                    sprintf(nil "%d label%s selected, "
                        flSelLabelCount
                        if(flSelLabelCount==1 then "" else "s")
                    )
                else
                    ""
                )
                strcat(
                    if(flSelInstCount>0 then
                        sprintf(nil "%d instance%s selected, "
                            flSelInstCount
                            if(flSelInstCount==1 then "" else "s")
                        )
                    else
                        ""
                    )
                    if(flSelNets then
                        sprintf(nil "%d net%s selected, "
                            length(flSelNets)
                            if(length(flSelNets)==1 then "" else "s")
                        )
                    else
                        ""
                    )
                )
                cond(
                    (flMatches>0
                        sprintf(nil "%d mark%s" flMatches if(flMatches==1 then "" else "s"))
                    )
                    (flCellSelects>0
                        "no marks"
                    )
                    (t
                        "nothing marked"
                    )
                )
                sprintf(nil " (%s)" flTimeText())
            )
        )

        when(direction=='S2L
            pinLine=sprintf(nil
                "[PIN-FIND] expected=%d located=%d candidate=%d pinMarks=%d candidateMarks=%d labelOnlyMarks=%d missingIdentity=%d missingPin=%d ambiguous=%d scopeProblems=%d"
                flExpectedPins
                flFoundPins
                flCandidatePins
                flPinMarks
                flCandidateMarks
                flLabelOnlyMarks
                flMissingIdentity
                flMissingPins
                flAmbiguousPins
                flScopeProblems
            )

            summary=strcat(summary "\n" pinLine)

            when(flVerbose
                printf("%s\n" pinLine)

                when(flExpectedPins>0
                    printf(
                        "[PIN-FIND] Marks show required terminals. Routing connectivity was not checked.\n"
                    )
                )
            )

            when(flVerbose && flCandidatePins>0
                printf(
                    "[PIN-FIND] Box+X marks are CANDIDATE terminals. Verify the intended instance.\n"
                )
            )

            when(flVerbose && flLabelOnlyMarks>0
                printf(
                    "[PIN-FIND] LABEL ONLY donuts are on instance-name labels; the pin position was not found.\n"
                )
            )
        )

        flLastReport=cons(
            summary
            append(
                reverse(flWarnings)
                append(reverse(flNotes) reverse(flDetails))
            )
        )

        when(flVerbose && flDetailOmitted>0
            printf(
                "[FINDER] Detail lines suppressed=%d\n"
                flDetailOmitted
            )
        )

        when(flWarningCount>flWarningLimit
            printf(
                "[FINDER] More warnings saved. Run flPrintLastReport() for all details.\n"
            )
        )

        shown=append(
            reverse(flAlerts)
            if(flMatches+flCellSelects==0 then reverse(flSoftAlerts) else nil)
        )

        when(flShowWarningPopup && shown
            ; Short: mode and result, then the messages without their tags.
            text=sprintf(nil "mode=%s; %s\n\n"
                flModeName()
                if(flMatches>0 then
                    sprintf(nil "%d mark%s" flMatches if(flMatches==1 then "" else "s"))
                else
                    "nothing marked"
                )
            )

            count=0

            foreach(message shown
                when(count<flPopupLines
                    text=strcat(text flStripTag(message) "\n")
                )
                count=count+1
            )

            when(count>flPopupLines
                text=strcat(
                    text
                    sprintf(nil "... %d more: flPrintLastReport()\n" count-flPopupLines)
                )
            )

            flShowSummary(text)
        )

        return(t)
    )
)

procedure(flRun(cv direction)
    prog((flResultBBox flVisits flMatches flPinMarks flUnsupported
          flPartial flDetailCount flDetailOmitted flOccurrences flMasters
          flMasterCount flIndexTable flChildTable flNeedTable flNameTable
          flScopeSet flResolveCache flInsideCache flViewCache flOpenedViews
          flWarnings flWarningCount flNotes flZeroTargets flFoundNames
          flExpectedPins flFoundPins flCandidatePins flCandidateMarks
          flMissingIdentity flMissingPins flAmbiguousPins flScopeProblems
          flTraversalLimited flEIP flSearchWindow flDisplayCV
          flKindTable flMarkScale flLabelOnlyMarks flAlerts flAlertCount
          flKnownLabels flCurrentSchInsts flRootCV flDetails
          flSelLabelCount flSelInstCount flSoftAlerts flSoftCount flSelNets
          flCellSelects flCellTargets flBlockSkips
          flDisplayPath flTraceSeen flTraceCount flTraceLimited flProbeSeen
          flTopFound flSkipNames flCellBelow flSourceMasters flLayRestrict
          flLaySkipTop flByName
          allTargets flLaySourceTable flLayMismatch timeWas hint
          flStartTime flTimeTicks flLastElapsed flTimeStopped flHardStopped
          flReachTable flMatchCache flGroupMemo flCellSelected flBoxSeen
          flProbeOrder
          flCellsBelowTable flPinGroupMemo flCurrentPairs
          win r path shown)

        flVisits=0
        flMatches=0
        flPinMarks=0
        flUnsupported=0
        flDetailCount=0
        flDetailOmitted=0
        flWarningCount=0
        flZeroTargets=0
        flMasterCount=0
        flExpectedPins=0
        flFoundPins=0
        flCandidatePins=0
        flCandidateMarks=0
        flMissingIdentity=0
        flMissingPins=0
        flAmbiguousPins=0
        flScopeProblems=0
        flLabelOnlyMarks=0
        flAlertCount=0
        flSelLabelCount=0
        flSelInstCount=0
        flSelNets=nil
        flSoftCount=0
        flCellSelects=0
        flBlockSkips=0
        flDisplayPath="/"
        flTraceSeen=makeTable('flTraceSeen nil)
        flProbeSeen=makeTable('flProbeSeen nil)
        ; Probe colors in the same order as the layout marks.
        flProbeOrder=car(errset(flPalette(cv) nil))
        flTraceCount=0
        flTopFound=makeTable('flTopFound nil)
        flLaySourceTable=makeTable('flLaySourceTable nil)
        flVariantCache=makeTable('flVariantCache nil)
        flCellsBelowTable=makeTable('flCellsBelowTable nil)
        flPinGroupMemo=makeTable('flPinGroupMemo nil)
        flBoxSeen=makeTable('flBoxSeen nil)
        flStartTime=getCurrentTime()
        flTimeTicks=0
        flLastElapsed=0
        flReachTable=makeTable('flReachTable nil)
        flMatchCache=makeTable('flMatchCache nil)
        flGroupMemo=makeTable('flGroupMemo nil)

        flMarkScale=1.0
        flKindTable=makeTable('flKindTable nil)
        flRootCV=cv
        flIndexTable=makeTable('flIndexTable nil)
        flChildTable=makeTable('flChildTable nil)
        flNeedTable=makeTable('flNeedTable nil)
        flNameTable=makeTable('flNameTable nil)

        win=hiGetCurrentWindow()
        unless(win return(nil))

        shown=geGetWindowCellView(win)
        flSearchWindow=win
        flDisplayCV=shown
        flEIP=(cv!=shown && direction=='S2L)

        ; S2L supports EIP in both search modes.
        ; The existing L2S hierarchical-probe restriction remains.
        when(
            cv!=shown &&
            flBottomMode &&
            direction=='L2S

            printf(
                "[FINDER] Exit edit-in-place before this search.\n"
            )
            return(nil)
        )

        when(
            (direction=='S2L && !flSchTargets) ||
            (direction=='L2S && !flLayTargets && !flLayCellTargets)

            printf(
                "[FINDER] Capture names in the source window first.\n"
            )
            return(nil)
        )

        flLastReport=nil
        flClearOwned(direction)

        r=errset(
            if(direction=='S2L then
                flSearchLayout(cv)
            else
                errset(win~>probeTraverseHierarchy=nil nil)
                errset(win~>probeNetDisplayHierarchyLevel=0 nil)

                path=geGetInstHier()
                unless(stringp(path) path="/")

                while(
                    strlen(path)>1 &&
                    substring(path strlen(path) 1)=="/"

                    path=substring(
                        path 1 strlen(path)-1
                    )
                )

                flDisplayPath=path

                ; First pass: below the searched cell only inside the
                ; schematic of the layout cell the labels were saved in.
                flLayRestrict=and(
                    flBottomMode
                    flLaySourceCell
                    !flLaySourceP(cv~>cellName cv~>libName)
                )

                ; Opened above the saved layout cell: the label belongs to
                ; that cell, so same names at this level are not used.
                flLaySkipTop=and(
                    flLayRestrict
                    car(errset(flHasLaySource(cv nil) nil))
                )
                flByName=nil

                flWalkSchematic(
                    cv path nil 0 nil win
                )

                flLaySkipTop=nil

                ; The saved layout cell's schematic is below here but has
                ; no such net: the label does not match the schematic. Said
                ; at once (with a hint); no slow search of every cell.
                when(
                    and(
                        flLayRestrict
                        !flTimeStopped
                        car(errset(flHasLaySource(cv nil) nil))
                    )

                    flLayRestrict=nil

                    foreach(name flLayTargets
                        unless(member(name flFoundNames)
                            flLayMismatch=cons(name flLayMismatch)
                            timeWas=flTimeStopped
                            hint=flNetHint(cv name)

                            ; The hint search may reach the time limit; that
                            ; is not a search failure.
                            flTimeStopped=timeWas

                            flZeroTargets=flZeroTargets+1

                            flSoftAlert(sprintf(nil
                                "[L2S] %s: not a net or instance in schematic %s (label saved in %s layout) - check the label%s"
                                name flLaySourceCell flLaySourceCell
                                flNetHintText(name hint)
                            ))
                        )
                    )
                )

                ; That cell is not below here: search every cell by name.
                when(flLayRestrict
                    flLayRestrict=nil
                    allTargets=flLayTargets
                    flLayTargets=nil

                    foreach(name allTargets
                        unless(member(name flFoundNames)
                            flLayTargets=cons(name flLayTargets)
                        )
                    )

                    flLayTargets=reverse(flLayTargets)

                    when(flLayTargets
                        flByName=t

                        flWalkSchematic(
                            cv path nil 0 nil win
                        )

                        flByName=nil
                    )

                    flLayTargets=allTargets
                )

                ; Layout instances / mosaics saved by cell name.
                when(flLayCellTargets
                    flWalkCells(cv path nil 0 nil win)
                )

                ; Only the found objects of this cell stay selected:
                ; instances, blocks and net wires.
                when(flCellSelected
                    unless(errset(geDeselectAll(win) nil)
                        errset(geDeselectAllFig(cv) nil)
                    )

                    flSelInstCount=0

                    foreach(fig reverse(flCellSelected)
                        errset(geSelectFig(fig) nil)
                        flSelectionRecords=cons(
                            list('L2S fig)
                            flSelectionRecords
                        )

                        ; Instances and mosaics; net wires are counted
                        ; as nets.
                        unless(member(fig~>objType list("line" "path"))
                            flSelInstCount=flSelInstCount+1
                        )
                    )

                    flSelLabelCount=0
                )
            )
            t
        )

        foreach(opened flOpenedViews
            errset(dbClose(opened) nil)
        )

        unless(r
            flClearOwned(direction)
            flResultBBox=nil
            flMatches=0
            flPinMarks=0
            flFoundPins=0
            flCellSelects=0

            flAlert(
                if(flHardStopped then
                    sprintf(nil
                        "[FINDER] Search stopped after %d s (too many connections); new Finder visuals cleared. Use CURRENT or add a net label."
                        flLastElapsed
                    )
                else
                    "[FINDER] Search failed; new Finder visuals cleared. See preceding CIW error."
                )
            )
        )

        ; Time limit reached: the marks found so far stay.
        when(r && flTimeStopped
            flAlert(
                if(direction=='S2L then
                    sprintf(nil
                        "[S2L] Pin guide stopped after %L s (too many connections); pin marks may be missing. Add a net label or use CURRENT."
                        flTimeoutSeconds
                    )
                else
                    sprintf(nil
                        "[L2S] Search stopped after %L s (too many cells); results may be incomplete. Use CURRENT or search from a lower cell."
                        flTimeoutSeconds
                    )
                )
            )
        )

        when(r && direction=='L2S
            foreach(name flLayTargets
                unless(member(name flFoundNames) || member(name flLayMismatch)
                    flZeroTargets=flZeroTargets+1

                    flSoftAlert(sprintf(nil
                        "[L2S] %s: not found"
                        name
                    ))
                )
            )

            foreach(cell flLayCellTargets
                unless(member(strcat("cell " cell) flFoundNames)
                    flZeroTargets=flZeroTargets+1

                    flSoftAlert(
                        if(!flBottomMode && car(errset(flCellsBelow(cv nil) nil)) then
                            sprintf(nil
                                "[L2S] cell %s: not in this cell (below it). Use CURRENT TO BOTTOM."
                                cell
                            )
                        else
                            sprintf(nil "[L2S] cell %s: not found" cell)
                        )
                    )
                )
            )
        )

        when(flTraversalLimited
            flPartial=t
            flNote(
                "[FINDER] Hierarchy visit/depth limit or recursive hierarchy encountered; results may be incomplete."
            )
        )

        when(flUnsupported>0
            flNote(sprintf(nil
                "[FINDER] Unsupported hierarchy objects skipped=%d"
                flUnsupported
            ) t)
        )

        flZoom(win)
        flFinishReport(direction)

        return(r && (flMatches>0 || flCellSelects>0) && !flPartial)
    )
)

procedure(findSchLay()
    prog((cv)
        flTrace(sprintf(nil "[S2L] mode=%s" flModeName()))

        cv=geGetEditCellView()
        unless(cv return(nil))

        case(cv~>cellViewType
            ("schematic"
                return(flCaptureSch(cv))
            )
            ("maskLayout"
                return(flRun(cv 'S2L))
            )
            (t
                printf("[S2L] Activate schematic or layout.\n")
            )
        )

        return(nil)
    )
)

procedure(findLaySch()
    prog((cv)
        flTrace(sprintf(nil "[L2S] mode=%s" flModeName()))

        cv=geGetEditCellView()
        unless(cv return(nil))

        case(cv~>cellViewType
            ("maskLayout"
                return(flCaptureLay())
            )
            ("schematic"
                return(flRun(cv 'L2S))
            )
            (t
                printf("[L2S] Activate layout or schematic.\n")
            )
        )

        return(nil)
    )
)

procedure(clearFindMarks()
    flClearOwned(nil)
    hiUpdate()

    printf(
        "[FINDER] mode=%s; Finder visuals cleared.\n"
        flModeName()
    )

    t
)

; Mode popup: modeless, closes by itself; separate from the summary
; window, so an open summary stays.
; serial: close only that popup (timer); nil: whichever is open.
procedure(flCloseModePopup(@optional serial)
    prog(()
        unless(
            flModeOpen && flModeBox &&
            (!serial || serial==flModeSerial)

            return(t)
        )

        flModeOpen=nil

        errset(
            evalstring(sprintf(nil "hiDBoxOK(%s)" get_pname(flModeBox)))
            nil
        )

        return(t)
    )
)

procedure(flShowModePopup(text)
    prog((r name)
        flCloseModePopup()

        unless(numberp(flModeCloseSeconds) && flModeCloseSeconds>0
            return(nil)
        )

        flModeSerial=flModeSerial+1
        name=stringToSymbol(
            sprintf(nil "flFinderMode%d" flModeSerial)
        )

        r=errset(
            hiDisplayAppDBox(
                ?name name
                ?dboxBanner "Finder mode"
                ?dboxText text
                ?dialogType hicInformationDialog
                ?dialogStyle 'modeless
                ?buttonLayout 'Close
            )
            nil
        )

        ; No modal fallback: a popup that must be closed by hand would
        ; get in the way. The CIW line is enough.
        unless(r return(nil))

        flModeBox=name
        flModeOpen=t

        errset(
            hiRegTimer(
                sprintf(nil "flCloseModePopup(%d)" flModeSerial)
                max(1 fix(flModeCloseSeconds*10))
            )
            nil
        )

        return(t)
    )
)

procedure(Toggle_current_or_current_to_bottom()
    flBottomMode=!flBottomMode
    flSchTargets=nil
    flLayTargets=nil
    flSourceCell=nil
    flSourceLib=nil
    flLaySourceCell=nil
    flLayCellTargets=nil

    printf(
        "[FINDER] mode=%s; capture source names again.\n"
        flModeName()
    )

    flShowModePopup(sprintf(nil
        "mode=%s\nCapture source names again."
        flModeName()
    ))

    flBottomMode
)

; ======================================================================
; KEY SETTINGS - START
; ----------------------------------------------------------------------
; To use your own keys instead: put ; at the start of each
; hiSetBindKey line below, then set the keys in your own file.
; ======================================================================

; Keypad 1: save in schematic -> find in layout
hiSetBindKey("Schematics"   "<Key>KP_1"         "findSchLay()")
hiSetBindKey("Layout"       "<Key>KP_1"         "findSchLay()")

; Keypad 3: save in layout -> find in schematic
hiSetBindKey("Schematics"   "<Key>KP_3"         "findLaySch()")
hiSetBindKey("Layout"       "<Key>KP_3"         "findLaySch()")

; Keypad 2: mode CURRENT / CURRENT TO BOTTOM
hiSetBindKey("Schematics"   "<Key>KP_2"         "Toggle_current_or_current_to_bottom()")
hiSetBindKey("Layout"       "<Key>KP_2"         "Toggle_current_or_current_to_bottom()")

; Keypad dot: clear Finder marks (KP_Delete = keypad dot, NumLock off)
hiSetBindKey("Schematics"   "<Key>KP_Decimal"   "clearFindMarks()")
hiSetBindKey("Layout"       "<Key>KP_Decimal"   "clearFindMarks()")
hiSetBindKey("Schematics"   "<Key>KP_Delete"    "clearFindMarks()")
hiSetBindKey("Layout"       "<Key>KP_Delete"    "clearFindMarks()")

; ======================================================================
; KEY SETTINGS - END
; ======================================================================

printf(
    "[FINDER] Loaded %s; mode=%s\n"
    flVersion
    flModeName()
)
