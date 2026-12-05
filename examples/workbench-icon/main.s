; workbench-icon: give a program a Workbench icon. The program builds a
; DiskObject, writes it to disk as a .info file with icon.library
; PutDiskObject, reads it back with GetDiskObject, finds a tool type with
; FindToolType and draws the icon's image with Intuition DrawImage.
;
; There are four example parts: the DiskObject, its Image and its tool
; types (part 1), open icon.library and write the .info file (part 2),
; read the .info file and its fields (part 3), and draw the image, then
; free the DiskObject (part 4). The context opens dos.library and
; intuition.library, reads the written file back as raw bytes for the
; check, opens a screen to draw on, and reports the checkpoint.
;
; Variants (amiga.toml): PROJECT writes a project icon with a default tool,
; SELECT adds a second image, HANDMADE writes the .info bytes with DOS
; instead of PutDiskObject (the layout that a host tool must write), and
; FROM_PICTURE writes nothing: build made the .info file from crate.png
; with scripts/icon.py and put it on the disk.
; Controls: NO_MAGIC leaves do_Magic and do_Version 0, MOVED draws the
; image 1 pixel to the right of where the check looks.
;
; Sources, read 2026-12-05 from the ADCD 2.1 pages at
; http://amigadev.elowar.com/read/ADCD_2.1/ (Wayback copies under
; web.archive.org/web/2026id_/http://amigadev.elowar.com/read/ADCD_2.1/):
; Libraries_Manual_guide node0238 (.info files), node0241 (DiskObject),
; node0242 (the Gadget and Image of an icon), node01BA (Image data in chip
; memory), node0243 (icon.library
; functions), node0244 (tool types).
; Includes_and_Autodocs_2._guide: workbench/workbench.i node0138,
; intuition/intuition.i node00D8 (Gadget, Image, flags), intuition/screens.i
; node00E1, graphics/view.i node00BC, graphics/gfx.i node00AA, autodocs
; node018A GetDiskObject, node018E PutDiskObject, node0187 FreeDiskObject,
; node0186 FindToolType, FD files icon_lib.fd node056E, dos_lib.fd node0584,
; intuition_lib.fd node0577, exec_lib.fd node0586.
; The file layout: Dirk Stoecker, "Amiga Icon Formats", 17 February 2002,
; http://www.evillabs.net/index.php/Amiga_Icon_Formats, read 2026-12-05,
; Wayback web.archive.org/web/20240411120617/http://www.evillabs.net/index.php/Amiga_Icon_Formats

CHECK         equ $100

; Library vector offsets: -(30 + 6 x n) for the n-th function line of
; the FD file, bias 30.
OpenLibrary   equ -552              ; exec
Wait          equ -318              ; exec
Open          equ -30               ; dos
Close         equ -36               ; dos
Read          equ -42               ; dos
Write         equ -48               ; dos
GetDiskObject equ -78               ; icon
PutDiskObject equ -84               ; icon
FreeDiskObject equ -90              ; icon
FindToolType  equ -96               ; icon
OpenScreen    equ -198              ; intuition
DrawImage     equ -114              ; intuition

MODE_OLDFILE  equ 1005
MODE_NEWFILE  equ 1006

; workbench/workbench.i node0138 and intuition/intuition.i node00D8
WB_DISKMAGIC  equ $E310
WB_DISKVERSION equ 1
WBTOOL        equ 3
WBPROJECT     equ 4
NO_ICON_POSITION equ $80000000
GFLG_GADGIMAGE equ $0004
GFLG_GADGHCOMP equ $0000
GFLG_GADGHIMAGE equ $0002
GACT_RELVERIFY equ $0001
GACT_IMMEDIATE equ $0002
GTYP_BOOLGADGET equ $0001

; Offsets in a DiskObject (do_Gadget starts at 4) and an Image.
do_Magic      equ 0
do_Version    equ 2
gg_Width      equ 4+8
gg_Height     equ 4+10
gg_Flags      equ 4+12
gg_GadgetRender equ 4+18
gg_SelectRender equ 4+22
do_Type       equ 48
do_DefaultTool equ 50
do_ToolTypes  equ 54
do_StackSize  equ 74
ig_Width      equ 4
ig_Height     equ 6
ig_Depth      equ 8
ig_ImageData  equ 10
ig_PlanePick  equ 14
sc_RastPort   equ 84                ; 44 + vp_SIZEOF (40), screens.i, view.i

; Where the image is drawn on the screen.
DRAW_X        equ 16
DRAW_Y        equ 8
SELECT_X      equ 64

; Layout of the data section. The check reads it at the address in $108.
OFF_FILE      equ 1536              ; the .info file read back (768 bytes)
OFF_RESULT    equ 2304              ; the result block (520 bytes)
OFF_PLANE0    equ 4096              ; the screen bitplanes (8000 bytes each)
OFF_PLANE1    equ 4096+8000
FILE_MAX      equ 768

; The result block.
R_LIBOK       equ 0                 ; 1: icon.library opened
R_PUTOK       equ 4                 ; 1: the .info file was written
R_FILELEN     equ 8                 ; bytes read back from the .info file
R_GETOK       equ 12                ; 1: GetDiskObject returned a DiskObject
R_MAGIC       equ 16                ; do_Magic, do_Version (words)
R_GADGET      equ 20                ; gg_Width, gg_Height, gg_Flags (words)
R_TYPE        equ 26                ; do_Type (byte)
R_STACK       equ 28                ; do_StackSize
R_IMAGE       equ 32                ; ig_Width, ig_Height, ig_Depth, PlanePick, PlaneOnOff
R_SELIMAGE    equ 40                ; the same for the second image
R_SOUND       equ 48                ; FindToolType("SOUND"), 16 bytes
R_TOOL        equ 64                ; do_DefaultTool, 16 bytes
R_PLANES      equ 80                ; the first image's plane data, 216 bytes
R_SELPLANES   equ 296               ; the second image's plane data, 216 bytes
R_DOSOK       equ 512               ; 1: dos.library opened
R_INTOK       equ 516               ; 1: intuition.library opened
PLANES_MAX    equ 216

    IFD PROJECT
ICON_TYPE     equ WBPROJECT
    ELSE
ICON_TYPE     equ WBTOOL
    ENDC
    IFD SELECT
ICON_FLAGS    equ GFLG_GADGIMAGE|GFLG_GADGHIMAGE
    ELSE
ICON_FLAGS    equ GFLG_GADGIMAGE|GFLG_GADGHCOMP
    ENDC
    IFD NO_MAGIC
ICON_MAGIC    equ 0                 ; control: the check must fail
ICON_VERSION  equ 0
    ELSE
ICON_MAGIC    equ WB_DISKMAGIC
ICON_VERSION  equ WB_DISKVERSION
    ENDC
    IFD MOVED
DRAW_DX       equ 1                 ; control: the check must fail
    ELSE
DRAW_DX       equ 0
    ENDC

        section code,CODE
start:
; --- CONTEXT: open dos.library and intuition.library
        move.l  4.w,a6
        lea     dosname(pc),a1
        moveq   #33,d0
        jsr     OpenLibrary(a6)
        move.l  d0,dosbase
        lea     intname(pc),a1
        moveq   #33,d0
        jsr     OpenLibrary(a6)
        move.l  d0,intbase
        lea     data,a5             ; a5: the data section
        tst.l   dosbase             ; for the check only
        sne     d0
        and.l   #1,d0
        move.l  d0,OFF_RESULT+R_DOSOK(a5)
        tst.l   intbase             ; for the check only
        sne     d0
        and.l   #1,d0
        move.l  d0,OFF_RESULT+R_INTOK(a5)

; >>> EXAMPLE 2 of 4: open icon.library and write the .info file
        ; Kickstart 2.0 and later have icon.library in ROM. Kickstart 1.3
        ; loads it from LIBS: on the boot disk. Without it, carry on with
        ; no icon.
        move.l  4.w,a6
        lea     iconname(pc),a1
        moveq   #33,d0
        jsr     OpenLibrary(a6)
        move.l  d0,iconbase
        beq     report
        move.l  #1,OFF_RESULT+R_LIBOK(a5)     ; for the check only
    IFND FROM_PICTURE                ; that build put the .info file on the disk
    IFND HANDMADE
        ; PutDiskObject appends ".info" to the name. It writes the
        ; DiskObject as it is, so the magic and version must be set.
        move.l  iconbase,a6
        lea     iconfile,a0
        lea     diskobj,a1
        jsr     PutDiskObject(a6)
        tst.l   d0
        beq     report              ; IoErr() gives the reason
    ELSE
        ; Write bytes in the .info layout, as a host tool would make them.
        move.l  dosbase,a6
        move.l  #infofile,d1
        move.l  #MODE_NEWFILE,d2
        jsr     Open(a6)
        move.l  d0,d4
        beq     report
        move.l  d4,d1
        move.l  #handmade,d2
        move.l  #handmade_end-handmade,d3
        jsr     Write(a6)
        move.l  d0,d5
        move.l  d4,d1
        jsr     Close(a6)
        cmp.l   #handmade_end-handmade,d5
        bne     report
    ENDC
        move.l  #1,OFF_RESULT+R_PUTOK(a5)     ; for the check only
    ENDC
; <<< END EXAMPLE

; --- CONTEXT: read the written .info file back as bytes (for the check only)
        move.l  dosbase,a6
        move.l  #infofile,d1
        move.l  #MODE_OLDFILE,d2
        jsr     Open(a6)
        move.l  d0,d4
        beq.s   .noread
        move.l  d4,d1
        move.l  #data+OFF_FILE,d2
        move.l  #FILE_MAX,d3
        jsr     Read(a6)
        move.l  d0,OFF_RESULT+R_FILELEN(a5)
        move.l  d4,d1
        jsr     Close(a6)
.noread:

; >>> EXAMPLE 3 of 4: read the .info file and its fields
        move.l  iconbase,a6
        lea     iconfile,a0
        jsr     GetDiskObject(a6)   ; reads iconfile.info, 0 if it fails
        move.l  d0,a2               ; a2: the DiskObject
        tst.l   d0
        beq     report
        move.l  #1,OFF_RESULT+R_GETOK(a5)     ; for the check only
        lea     OFF_RESULT(a5),a3   ; copy the fields for the check only
        move.l  do_Magic(a2),R_MAGIC(a3)
        move.l  gg_Width(a2),R_GADGET(a3)
        move.w  gg_Flags(a2),R_GADGET+4(a3)
        move.b  do_Type(a2),R_TYPE(a3)
        move.l  do_StackSize(a2),R_STACK(a3)
        move.l  do_DefaultTool(a2),a0
        lea     R_TOOL(a3),a1
        bsr     copystr
        ; FindToolType returns a pointer to the text after "SOUND=".
        move.l  do_ToolTypes(a2),a0
        lea     soundname(pc),a1
        jsr     FindToolType(a6)
        move.l  d0,a0
        lea     R_SOUND(a3),a1
        bsr     copystr
        move.l  gg_GadgetRender(a2),a0
        lea     R_IMAGE(a3),a1
        lea     R_PLANES(a3),a4
        bsr     copyimage
        move.l  gg_SelectRender(a2),a0
        lea     R_SELIMAGE(a3),a1
        lea     R_SELPLANES(a3),a4
        bsr     copyimage
; <<< END EXAMPLE

; --- CONTEXT: a two-plane screen on a bitmap in the data section
        move.l  intbase,a6
        lea     newscreen,a0
        jsr     OpenScreen(a6)
        tst.l   d0
        beq.s   .free
        move.l  d0,a4

; >>> EXAMPLE 4 of 4: draw the image, then free the DiskObject
        lea     sc_RastPort(a4),a0
        move.l  gg_GadgetRender(a2),a1
        moveq   #DRAW_X+DRAW_DX,d0
        moveq   #DRAW_Y,d1
        jsr     DrawImage(a6)
        move.l  gg_SelectRender(a2),d0  ; the second image, if there is one
        beq.s   .free
        lea     sc_RastPort(a4),a0
        move.l  d0,a1
        moveq   #SELECT_X,d0
        moveq   #DRAW_Y,d1
        jsr     DrawImage(a6)
.free:
        ; Free only a DiskObject from GetDiskObject. The screen keeps
        ; the pixels.
        move.l  iconbase,a6
        move.l  a2,a0
        jsr     FreeDiskObject(a6)
; <<< END EXAMPLE

; --- CONTEXT: report the checkpoint, then hold the screen
report:
        move.l  #1,CHECK+4.w        ; for the check only
        move.l  #data,CHECK+8.w
        move.l  #"CHKP",CHECK.w
.hold:  move.l  4.w,a6
        moveq   #0,d0
        jsr     Wait(a6)            ; wait for no signal: hold for ever
        bra.s   .hold

; --- CONTEXT: copy a string from a0 to a1, at most 15 bytes (for the check only)
copystr:
        move.l  a0,d0
        beq.s   .done
        moveq   #15-1,d1
.loop:  move.b  (a0)+,(a1)+
        dbeq    d1,.loop
.done:  rts

; --- CONTEXT: copy the Image at a0 to a1 (8 bytes) and its planes to a4
; (for the check only)
copyimage:
        move.l  a0,d0
        beq.s   .done
        move.l  ig_Width(a0),(a1)+  ; width, height
        move.w  ig_Depth(a0),(a1)+
        move.w  ig_PlanePick(a0),(a1)+  ; PlanePick, PlaneOnOff
        ; Plane size: words per row x 2 x height x depth.
        move.w  ig_Width(a0),d0
        add.w   #15,d0
        lsr.w   #4,d0
        add.w   d0,d0
        mulu    ig_Height(a0),d0
        mulu    ig_Depth(a0),d0
        cmp.l   #PLANES_MAX,d0
        bls.s   .size
        move.l  #PLANES_MAX,d0
.size:  move.l  ig_ImageData(a0),a0
        bra.s   .next
.loop:  move.b  (a0)+,(a4)+
.next:  dbf     d0,.loop
.done:  rts

dosname   dc.b  "dos.library",0
intname   dc.b  "intuition.library",0
iconname  dc.b  "icon.library",0
soundname dc.b  "SOUND",0
          even

        section data,DATA_C         ; image data in chip memory (RKM node01BA)
data:
; >>> EXAMPLE 1 of 4: the DiskObject, its Image and its tool types
diskobj:                            ; data + 0
        dc.w    ICON_MAGIC          ; do_Magic: WB_DISKMAGIC
        dc.w    ICON_VERSION        ; do_Version: WB_DISKVERSION
        dc.l    0                   ; gg_NextGadget
        dc.w    0,0                 ; gg_LeftEdge, gg_TopEdge
        dc.w    40,19               ; gg_Width, gg_Height: image + 1 line
        dc.w    ICON_FLAGS          ; GADGIMAGE + the highlight mode
        dc.w    GACT_RELVERIFY|GACT_IMMEDIATE
        dc.w    GTYP_BOOLGADGET
        dc.l    image               ; gg_GadgetRender: the image
    IFD SELECT
        dc.l    selimage            ; gg_SelectRender: the selected image
    ELSE
        dc.l    0                   ; gg_SelectRender: none (complement)
    ENDC
        dc.l    0,0,0               ; GadgetText, MutualExclude, SpecialInfo
        dc.w    0                   ; gg_GadgetID
        dc.l    0                   ; gg_UserData
        dc.b    ICON_TYPE,0         ; do_Type, pad
    IFD PROJECT
        dc.l    deftool             ; do_DefaultTool: the program to run
    ELSE
        dc.l    0                   ; do_DefaultTool: none for a tool
    ENDC
        dc.l    tooltypes           ; do_ToolTypes
        dc.l    NO_ICON_POSITION    ; do_CurrentX: Workbench picks a place
        dc.l    NO_ICON_POSITION    ; do_CurrentY
        dc.l    0                   ; do_DrawerData: none (not a drawer)
        dc.l    0                   ; do_ToolWindow
        dc.l    8192                ; do_StackSize
        dc.w    0                   ; pad to data + 80
image:                              ; data + 80
        dc.w    0,0,40,18,2         ; left, top, width, height, depth
        dc.l    planes              ; ig_ImageData
        dc.b    3,0                 ; PlanePick 3, PlaneOnOff 0
        dc.l    0                   ; ig_NextImage
planes:                             ; data + 100: 2 planes, 3 words x 18 rows
        ; plane 0
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0001111111111111,%1111111111111111,%1110000000000000
        dc.w    %0001000000000000,%0000000000000000,%0011000000000000
        dc.w    %0001000111111111,%1111111111111110,%0011000000000000
        dc.w    %0001011100111111,%1111111111110011,%1011000000000000
        dc.w    %0001011111001111,%1111111111001111,%1011000000000000
        dc.w    %0001011111111001,%1111111001111111,%1011000000000000
        dc.w    %0001011111111111,%0011001111111111,%1011000000000000
        dc.w    %0001011111111111,%1000011111111111,%1011000000000000
        dc.w    %0001011111111110,%0111100111111111,%1011000000000000
        dc.w    %0001011111110011,%1111111100111111,%1011000000000000
        dc.w    %0001011110011111,%1111111111100111,%1011000000000000
        dc.w    %0001011001111111,%1111111111111001,%1011000000000000
        dc.w    %0001001111111111,%1111111111111111,%0011000000000000
        dc.w    %0001000000000000,%0000000000000000,%0011000000000000
        dc.w    %0001111111111111,%1111111111111111,%1111000000000000
        dc.w    %0000111111111111,%1111111111111111,%1111000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        ; plane 1
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
selimage:                           ; data + 316
        dc.w    0,0,40,18,2
        dc.l    selplanes
        dc.b    3,0
        dc.l    0
selplanes:                          ; data + 336: colours 2 and 3 swapped
        ; plane 0
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0001111111111111,%1111111111111111,%1110000000000000
        dc.w    %0001111111111111,%1111111111111111,%1111000000000000
        dc.w    %0001111000000000,%0000000000000001,%1111000000000000
        dc.w    %0001100011000000,%0000000000001100,%0111000000000000
        dc.w    %0001100000110000,%0000000000110000,%0111000000000000
        dc.w    %0001100000000110,%0000000110000000,%0111000000000000
        dc.w    %0001100000000000,%1100110000000000,%0111000000000000
        dc.w    %0001100000000000,%0111100000000000,%0111000000000000
        dc.w    %0001100000000001,%1000011000000000,%0111000000000000
        dc.w    %0001100000001100,%0000000011000000,%0111000000000000
        dc.w    %0001100001100000,%0000000000011000,%0111000000000000
        dc.w    %0001100110000000,%0000000000000110,%0111000000000000
        dc.w    %0001110000000000,%0000000000000000,%1111000000000000
        dc.w    %0001111111111111,%1111111111111111,%1111000000000000
        dc.w    %0001111111111111,%1111111111111111,%1111000000000000
        dc.w    %0000111111111111,%1111111111111111,%1111000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        ; plane 1
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
tooltypes:                          ; data + 552: pointers, then 0
        dc.l    tt_sound,tt_speed,0
tt_sound  dc.b  "SOUND=ON",0        ; data + 564
tt_speed  dc.b  "SPEED=FAST",0      ; data + 573
deftool   dc.b  "workbench-icon",0  ; data + 584
; <<< END EXAMPLE
        even
; --- CONTEXT: names and library bases
    IFD PROJECT
iconfile  dc.b  "save1",0           ; a data file that the program saved
infofile  dc.b  "save1.info",0
    ELSE
iconfile  dc.b  "workbench-icon",0  ; the program's own file name
infofile  dc.b  "workbench-icon.info",0
    ENDC
          even
dosbase   dc.l  0
intbase   dc.l  0
iconbase  dc.l  0
newscreen:
        dc.w    0,0,320,200,2       ; lowres, two planes
        dc.b    0,1
        dc.w    0                   ; ns_ViewModes
        dc.w    $014F               ; CUSTOMSCREEN|CUSTOMBITMAP|SCREENQUIET
        dc.l    0,0,0,bitmap        ; font, title, gadgets, custom bitmap
bitmap:
        dc.w    40,200              ; bytes per row, rows
        dc.b    0,2                 ; flags, depth
        dc.w    0
        dc.l    data+OFF_PLANE0,data+OFF_PLANE1,0,0,0,0,0,0

    IFD HANDMADE
; --- the .info bytes of the tool icon, in the layout of the guide. A
; pointer on disk only says whether the item follows: write 1 or 0.
handmade:
        dc.w    WB_DISKMAGIC,WB_DISKVERSION
        dc.l    0                   ; gg_NextGadget
        dc.w    0,0,40,19
        dc.w    GFLG_GADGIMAGE|GFLG_GADGHCOMP
        dc.w    GACT_RELVERIFY|GACT_IMMEDIATE
        dc.w    GTYP_BOOLGADGET
        dc.l    1                   ; gg_GadgetRender: image 1 follows
        dc.l    0                   ; gg_SelectRender: no image 2
        dc.l    0,0,0
        dc.w    0
        dc.l    0                   ; gg_UserData
        dc.b    WBTOOL,0
        dc.l    0                   ; do_DefaultTool: no text
        dc.l    1                   ; do_ToolTypes: tool types follow
        dc.l    NO_ICON_POSITION,NO_ICON_POSITION
        dc.l    0,0                 ; do_DrawerData, do_ToolWindow
        dc.l    8192
        dc.w    0,0,40,18,2         ; image 1
        dc.l    1                   ; ig_ImageData: plane data follows
        dc.b    3,0
        dc.l    0
        ; plane 0
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0001111111111111,%1111111111111111,%1110000000000000
        dc.w    %0001000000000000,%0000000000000000,%0011000000000000
        dc.w    %0001000111111111,%1111111111111110,%0011000000000000
        dc.w    %0001011100111111,%1111111111110011,%1011000000000000
        dc.w    %0001011111001111,%1111111111001111,%1011000000000000
        dc.w    %0001011111111001,%1111111001111111,%1011000000000000
        dc.w    %0001011111111111,%0011001111111111,%1011000000000000
        dc.w    %0001011111111111,%1000011111111111,%1011000000000000
        dc.w    %0001011111111110,%0111100111111111,%1011000000000000
        dc.w    %0001011111110011,%1111111100111111,%1011000000000000
        dc.w    %0001011110011111,%1111111111100111,%1011000000000000
        dc.w    %0001011001111111,%1111111111111001,%1011000000000000
        dc.w    %0001001111111111,%1111111111111111,%0011000000000000
        dc.w    %0001000000000000,%0000000000000000,%0011000000000000
        dc.w    %0001111111111111,%1111111111111111,%1111000000000000
        dc.w    %0000111111111111,%1111111111111111,%1111000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        ; plane 1
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000111111111111,%1111111111111111,%1100000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.w    %0000000000000000,%0000000000000000,%0000000000000000
        dc.l    (2+1)*4             ; tool types: (count + 1) x 4
        dc.l    9
        dc.b    "SOUND=ON",0        ; length with the NUL, then the text
        dc.l    11
        dc.b    "SPEED=FAST",0
handmade_end:
        even
    ENDC
        ds.b    OFF_FILE-(*-data)   ; the file buffer starts at data + 1536
        ds.b    OFF_PLANE0-OFF_FILE ; file buffer, result block, spare
        ds.b    8000*2              ; the screen bitplanes
