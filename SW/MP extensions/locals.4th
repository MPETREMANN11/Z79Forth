\ Adresses lues dans le code des mots de la ROM
\ Vérification préalable (en HEX) : (OK)
\   ' DEPTH C@ .  -> CC     ' ABORT 2 + C@ .  -> BD
\   ' DUP 5 + C@ . -> 7E    ' DROP C@ .       -> 7E
\   ' BLK C@ .    -> 8E     ' LAST C@ .       -> 9E ou BE
' DEPTH 1+ @   CONSTANT NSTBOT   \ ldd #NSTBOT
' ABORT 3 + @  CONSTANT SYSTHR8  \ ldb #EABORT / jsr SYSTHR8
' DUP 6 + @    CONSTANT NPUSH    \ jsr MIN1PST / ldx ,u / jmp NPUSH
' DROP 1+ @    CONSTANT NPOP     \ jmp NPOP

\ Adresse de l'opérande d'un "ldx" direct ($9E) ou étendu ($BE).
\ La page directe est celle de UBLK (ldx #UBLK dans BLK).
: DPADDR ( xt -- addr )
  DUP C@ $9E = IF 1+ C@ ['] BLK 1+ @ $FF00 AND OR
  ELSE 1+ @ THEN ;
' LAST DPADDR  CONSTANT LSTWAD   \ ldx LSTWAD / jmp NPUSH
\ Contrôle : LSTWAD @ LAST = .   doit afficher -1

\ RELFEAT : 1 si les en-têtes portent un octet de somme de contrôle
: RFPRB ;
' RFPRB LAST - 8 -  CONSTANT RELFEAT

\ LOCINI ( X = n ) : déplace n cellules de la pile de données
\    vers un cadre alloué sur S. Appelé par "ldx #n / jsr LOCINI".
: LOCINI ; -1 ALLOT
$1F C, $10 C,            \ tfr  x,d
$10 C, $48 C,            \ lsld
$1F C, $06 C,            \ tfr  d,w
$1F C, $30 C,            \ tfr  u,d
$10 C, $30 C, $60 C,     \ addr w,d
$10 C, $83 C, NSTBOT ,   \ cmpd #NSTBOT
$22 C, $0E C,            \ bhi  @udf
$35 C, $20 C,            \ puls y
$1F C, $41 C,            \ tfr  s,x
$10 C, $32 C, $61 C,     \ subr w,x
$1F C, $14 C,            \ tfr  x,s
$11 C, $38 C, $31 C,     \ tfm  u+,x+
$6E C, $A4 C,            \ jmp  ,y
$C6 C, $FC C,            \ @udf: ldb #-4
$BD C, SYSTHR8 ,         \ jsr  SYSTHR8
MONITOR

\ Données du compilateur de locales
8 CONSTANT MAXLOC
44 MAXLOC * CONSTANT LOCBUFSZ
CREATE LOCBUF LOCBUFSZ ALLOT
CREATE LOCXT MAXLOC CELLS ALLOT
VARIABLE LP
VARIABLE NLOC
VARIABLE OLDLAST

: LOCACTIF? ( -- f )  LAST LOCBUF - LOCBUFSZ U< ;
: LEAS, ( n -- )  $32 C, $E8 C, C, ;
: LOCFIN ( -- )  NLOC @ 2* LEAS,  OLDLAST @ LSTWAD ! ;

\ Action d'une locale à la compilation : ldx k,s / jsr NPUSH
: LOCCOMP ( k -- )  $AE C, $60 OR C,  NPUSH COMPILE, ;

: >UPPER ( c -- C )
  DUP [CHAR] a < OVER [CHAR] z > OR 0= IF $20 - THEN ;

\ Construit dans LOCBUF un mot IMMEDIATE RESTRICT nommé par c-addr u,
\ dont le code est : ldx #k / jsr NPUSH / jmp LOCCOMP. Il devient la
\ tête du dictionnaire (LAST).
: LOCHDR ( c-addr u -- xt )
  DUP 31 > IF -19 THROW THEN
  LP @ >R
  \ longueur + IMD + RESTRICT
  DUP $C0 OR LP @ C!  1 LP +!
  0 ?DO  DUP I + C@ >UPPER LP @ C!  1 LP +!  LOOP  DROP
  LAST LP @ !  2 LP +!
  RELFEAT IF  0 LP @ C!  1 LP +!  THEN
  LP @
  $8E OVER C!      0 OVER 1+ !
  $BD OVER 3 + C!  NPUSH OVER 4 + !
  $7E OVER 6 + C!  ['] LOCCOMP OVER 7 + !
  9 LP +!
  R> LSTWAD ! ;

\ Les mots visibles
: {  ( "a b ... -- ... }" -- )
  LOCACTIF? IF -22 THROW THEN
  LAST OLDLAST !  0 NLOC !  LOCBUF LP !
  0 >R
  BEGIN
    BL WORD COUNT  DUP 0= IF -16 THROW THEN
    DUP 1 = IF OVER C@ [CHAR] } = ELSE 0 THEN 0=
  WHILE
    DUP 2 = IF OVER @ $2D2D = ELSE 0 THEN
    IF  2DROP  R> DROP -1 >R
    ELSE R@ IF 2DROP
      ELSE NLOC @ MAXLOC = IF -22 THROW THEN
        LOCHDR  NLOC @ CELLS LOCXT + !  1 NLOC +!
      THEN
    THEN
  REPEAT
  2DROP R> DROP
  \ la dernière locale déclarée reçoit le sommet de pile : 0,S
  NLOC @ 0 ?DO  NLOC @ 1- I - 2*  I CELLS LOCXT + @ 1+ !  LOOP
  NLOC @ IF  $8E C, NLOC @ ,  ['] LOCINI COMPILE,  THEN
; IMMEDIATE RESTRICT

\ TO nom : jsr NPOP / stx k,s
: TO ( "nom" -- )
  ' DUP LOCBUF - LOCBUFSZ U< 0= IF -22 THROW THEN
  1+ @  NPOP COMPILE,  $AF C, $60 OR C,
; IMMEDIATE RESTRICT

: EXIT
  LOCACTIF? IF NLOC @ 2* LEAS, $39 C, ELSE POSTPONE EXIT THEN
; IMMEDIATE RESTRICT

: DOES>   LOCACTIF? IF LOCFIN THEN  POSTPONE DOES> ; IMMEDIATE RESTRICT

\ En cas d'erreur dans un :NONAME avec locales (voir limites)
: LOCRESET ( -- )  LOCACTIF? IF OLDLAST @ LSTWAD ! THEN ;

\ ; en dernier : toutes les définitions ci-dessus utilisent l'ancien.
: ;       LOCACTIF? IF LOCFIN THEN  POSTPONE ; ; IMMEDIATE RESTRICT

\ 5. Essais
\ : moy { a b -- n }  a b + 2/ ;          10 20 moy .   -> 15
\ : ech { x y -- y x }  y x ;             1 2 ech . .   -> 1 2
\ : t+ { a b -- }  a b + TO a  a . ;      3 4 t+        -> 7
\ : fib { n -- f }  n 2 < IF n EXIT THEN
\   n 1- RECURSE  n 2 - RECURSE + ;       10 fib .      -> 55
\ : cpt { n -- }  n 0 ?DO I . LOOP ;      3 cpt         -> 0 1 2
\ : k { v -- } CREATE v , DOES> @ ;       5 k cinq cinq . -> 5
\ Après chaque essai :  .S  doit montrer une pile vide.
