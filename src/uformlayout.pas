(******************************************************************************)
(* uFormLayout                                                                *)
(*                                                                            *)
(* Version     : 0.01                                                         *)
(*                                                                            *)
(* Description : Die Formulare sind mit englischen Texten unter Windows       *)
(*               erstellt worden. Mit anderen Sprachen, Schriften oder        *)
(*               Plattformen sind die Texte oft breiter als der Platz, der    *)
(*               für sie vorgesehen ist. Diese Unit macht abgeschnittene      *)
(*               Texte wieder lesbar, ohne das die Formulare selbst           *)
(*               angepasst werden müssen.                                     *)
(*                                                                            *)
(* Warranty    : There is no warranty, neither in correctness of the          *)
(*               implementation, nor anything other that could happen         *)
(*               or go wrong, use at your own risk.                           *)
(*                                                                            *)
(* History     : 0.01 - Initial version                                       *)
(*                                                                            *)
(******************************************************************************)
Unit uformlayout;

{$MODE objfpc}{$H+}

Interface

Uses
  Classes, SysUtils, Forms, Controls;

(*
 * Schiebt / verbreitert die Komponenten von Form so, dass alle Beschriftungen lesbar sind.
 * Reicht der Platz nicht, dann bekommt die Komponente ihren Text als Hint.
 * Kann beliebig oft aufgerufen werden, passt schon alles wird auch nichts verändert.
 *)
Procedure FitFormTexts(Const Form: TCustomForm);

Implementation

Uses
  Graphics, StdCtrls, Buttons, ComCtrls, Grids, math;

Const
  Gap = 6; // Abstand zwischen 2 Komponenten
  CheckSize = 22; // Das Kästchen der Checkboxen / Radiobuttons
  ButtonBorder = 14; // Der Rand links + rechts vom Text eines Buttons
  MinFieldWidth = 60; // Schmaler darf ein Eingabefeld nicht werden

Type
  TControlArray = Array Of TControl;

Function TextWidth(Const Form: TCustomForm; Const c: TControl): integer;
Var
  sl: TStringList;
  i: Integer;
Begin
  result := 0;
  Form.Canvas.Font.Assign(c.Font);
  sl := TStringList.Create;
  sl.Text := StringReplace(c.Caption, '&', '', [rfReplaceAll]);
  For i := 0 To sl.Count - 1 Do Begin
    result := max(result, Form.Canvas.TextWidth(sl[i]));
  End;
  sl.free;
End;

// Die Breite die c braucht, damit sein Text vollständig zu sehen ist

Function NeededWidth(Const Form: TCustomForm; Const c: TControl): integer;
Begin
  result := c.Width;
  If c Is TCustomLabel Then Begin
    If TLabel(c).AutoSize And Not TLabel(c).WordWrap Then result := TextWidth(Form, c);
  End;
  If (c Is TCustomCheckBox) Then result := TextWidth(Form, c) + CheckSize;
  If (c Is TCustomButton) Then result := max(c.Width, TextWidth(Form, c) + ButtonBorder);
End;

Function IsField(Const c: TControl): Boolean; // Alles was man problemlos schmaler machen kann
Begin
  result := (c Is TCustomEdit) Or (c Is TCustomComboBox) Or (c Is TCustomListBox) Or (c Is TCustomGrid);
End;

Function IsFixedWidth(Const c: TControl): Boolean; // Breite wird vom Parent bestimmt
Begin
  result := (c.Align <> alNone) Or (Not c.Visible) Or ([akLeft, akRight] <= c.Anchors) And (Not IsField(c));
End;

Function SameRow(Const a, b: TControl): Boolean;
Begin
  result := (a.Top + a.Height > b.Top + 3) And (b.Top + b.Height > a.Top + 3);
End;

// Alle Komponenten, die genau wie c links (und ggf auch rechts) bündig sind, die sollen es auch bleiben

Function GetColumn(Const c: TControl; Fields: Boolean): TControlArray;
Var
  i: Integer;
  o: TControl;
Begin
  result := Nil;
  For i := 0 To c.Parent.ControlCount - 1 Do Begin
    o := c.Parent.Controls[i];
    If (o.Left <> c.Left) Or (o.Align <> alNone) Then Continue;
    If Fields Then Begin
      If Not IsField(o) Then Continue;
    End
    Else Begin
      If (o.ClassType <> c.ClassType) Or (o.Width <> c.Width) Then Continue;
    End;
    setlength(result, length(result) + 1);
    result[high(result)] := o;
  End;
End;

// Freier Platz rechts / links von c

Function FreeRight(Const c: TControl): integer;
Var
  i: Integer;
  o: TControl;
Begin
  result := c.Parent.ClientWidth - Gap - (c.Left + c.Width);
  For i := 0 To c.Parent.ControlCount - 1 Do Begin
    o := c.Parent.Controls[i];
    If (o = c) Or (Not o.Visible) Or (Not SameRow(o, c)) Then Continue;
    If o.Left >= c.Left + c.Width - 1 Then result := min(result, o.Left - Gap - (c.Left + c.Width));
  End;
  result := max(0, result);
End;

Function FreeLeft(Const Form: TCustomForm; Const c: TControl): integer;
Var
  i: Integer;
  o: TControl;
Begin
  result := c.Left - Gap;
  For i := 0 To c.Parent.ControlCount - 1 Do Begin
    o := c.Parent.Controls[i];
    If (o = c) Or (Not o.Visible) Or (Not SameRow(o, c)) Then Continue;
    If o.Left < c.Left Then result := min(result, c.Left - Gap - (o.Left + NeededWidth(Form, o)));
  End;
  result := max(0, result);
End;

// Die nächste Komponente rechts von c in der selben Zeile

Function RightNeighbour(Const c: TControl): TControl;
Var
  i: Integer;
  o: TControl;
Begin
  result := Nil;
  For i := 0 To c.Parent.ControlCount - 1 Do Begin
    o := c.Parent.Controls[i];
    If (o = c) Or (Not o.Visible) Or (Not SameRow(o, c)) Or (o.Left <= c.Left) Then Continue;
    If (result = Nil) Or (o.Left < result.Left) Then result := o;
  End;
End;

// Versucht rechts von c mindestens d Pixel frei zu bekommen, dazu darf alles, was nicht in einer Spalte steht weiter geschoben werden

Procedure PushRight(Const Form: TCustomForm; Const c: TControl; d: integer);
Var
  o: TControl;
Begin
  d := d - FreeRight(c);
  If d <= 0 Then exit;
  o := RightNeighbour(c);
  If Not assigned(o) Then exit;
  If IsFixedWidth(o) Or (akRight In o.Anchors) Then exit;
  If ((o Is TCustomButton) Or IsField(o)) And (length(GetColumn(o, IsField(o))) > 1) Then exit;
  If Not ((o Is TCustomCheckBox) Or (o Is TCustomLabel) Or (o Is TCustomButton) Or IsField(o)) Then exit;
  PushRight(Form, o, d);
  o.Left := o.Left + min(d, FreeRight(o));
End;

// Label, Checkboxen, Radiobuttons: alles was rechts davon steht und überdeckt wird muss weichen

Procedure FitLabel(Const Form: TCustomForm; Const c: TControl);
Var
  i, j, d: Integer;
  o: TControl;
  col: TControlArray;
  ok: Boolean;
Begin
  If akRight In c.Anchors Then exit;
  // Ragt der Text rechts raus und ist links noch Platz ?
  d := c.Left + NeededWidth(Form, c) - (c.Parent.ClientWidth - Gap Div 2);
  If d > 0 Then c.Left := c.Left - min(d, FreeLeft(Form, c));
  For i := 0 To c.Parent.ControlCount - 1 Do Begin
    o := c.Parent.Controls[i];
    If (o = c) Or (o.Left <= c.Left) Or (o.Align <> alNone) Or (Not o.Visible) Or (Not SameRow(o, c)) Then Continue;
    d := c.Left + NeededWidth(Form, c) + Gap - o.Left;
    If d <= Gap Div 2 Then Continue; // Passt
    If IsField(o) Then Begin
      col := GetColumn(o, true);
      ok := true;
      For j := 0 To high(col) Do Begin
        If col[j].Width - d < MinFieldWidth Then ok := false;
      End;
      If Not ok Then Continue;
      For j := 0 To high(col) Do Begin
        col[j].SetBounds(col[j].Left + d, col[j].Top, col[j].Width - d, col[j].Height);
      End;
    End
    Else Begin
      If (o Is TCustomCheckBox) Or (o Is TCustomLabel) Or (o Is TCustomButton) Then Begin
        PushRight(Form, o, d);
        d := min(d, FreeRight(o));
        If d > 0 Then o.Left := o.Left + d;
      End;
    End;
  End;
End;

// Buttons: Verbreitern, erst nach rechts, dann nach links, dann auf Kosten des Eingabefeldes daneben

Procedure FitButton(Const Form: TCustomForm; Const c: TControl);
Var
  col, fields: TControlArray;
  i, j, k, need, fr, fl, d: Integer;
  o: TControl;
  InRow: Boolean;
Begin
  If NeededWidth(Form, c) <= c.Width Then exit;
  col := GetColumn(c, false);
  need := 0;
  For i := 0 To high(col) Do Begin
    PushRight(Form, col[i], NeededWidth(Form, col[i]) - c.Width);
  End;
  fr := c.Parent.ClientWidth;
  fl := c.Parent.ClientWidth;
  For i := 0 To high(col) Do Begin
    need := max(need, NeededWidth(Form, col[i]) - c.Width);
    fr := min(fr, FreeRight(col[i]));
    fl := min(fl, FreeLeft(Form, col[i]));
  End;
  If fr + fl < need Then Begin
    // Das Eingabefeld links davon hat meistens genug Reserven
    For i := 0 To c.Parent.ControlCount - 1 Do Begin
      o := c.Parent.Controls[i];
      If (Not IsField(o)) Or (o.Align <> alNone) Or (Not SameRow(o, c)) Then Continue;
      If (o.Left + o.Width <= c.Left + 1) And (c.Left - (o.Left + o.Width) < 4 * Gap) Then Begin
        d := need - fr - fl;
        If o.Width - d < MinFieldWidth * 2 Then Continue;
        fields := GetColumn(o, true);
        // Haben nicht alle Buttons der Spalte ein Eingabefeld neben sich, dann wird nur dieser eine verbreitert
        For k := 0 To high(col) Do Begin
          InRow := false;
          For j := 0 To high(fields) Do Begin
            If SameRow(fields[j], col[k]) Then InRow := true;
          End;
          If (Not InRow) And (FreeLeft(Form, col[k]) < fl + d) Then Begin
            setlength(col, 1);
            col[0] := c;
            break;
          End;
        End;
        For j := 0 To high(fields) Do Begin
          InRow := false;
          For k := 0 To high(col) Do Begin
            If SameRow(fields[j], col[k]) Then InRow := true;
          End;
          If InRow And (fields[j].Left + fields[j].Width > c.Left - d - fl - Gap) Then Begin
            fields[j].Width := c.Left - d - fl - Gap - fields[j].Left;
          End;
        End;
        fl := fl + d;
        break;
      End;
    End;
  End;
  d := min(need, fr);
  j := min(need - d, fl);
  For i := 0 To high(col) Do Begin
    col[i].SetBounds(col[i].Left - j, col[i].Top, col[i].Width + d + j, col[i].Height);
  End;
End;

Procedure FitControls(Const Form: TCustomForm; Const Parent: TWinControl);
Var
  i: Integer;
  c: TControl;
Begin
  For i := 0 To Parent.ControlCount - 1 Do Begin
    c := Parent.Controls[i];
    If (Not IsFixedWidth(c)) And (c.Caption <> '') Then Begin
      If (c Is TCustomLabel) Or (c Is TCustomCheckBox) Then FitLabel(Form, c);
    End;
  End;
  For i := 0 To Parent.ControlCount - 1 Do Begin
    c := Parent.Controls[i];
    If (c Is TCustomButton) And (Not IsFixedWidth(c)) Then FitButton(Form, c);
    // Was jetzt noch nicht passt ist wenigstens noch als Hint lesbar
    If ((c Is TCustomButton) Or (c Is TCustomCheckBox)) And (c.Hint = '') And
      ((c.Width < NeededWidth(Form, c)) Or (c.Left + NeededWidth(Form, c) > Parent.ClientWidth)) Then Begin
      c.Hint := c.Caption;
      c.ShowHint := true;
    End;
  End;
  // Erst jetzt stehen die Breiten der Container fest
  For i := 0 To Parent.ControlCount - 1 Do Begin
    c := Parent.Controls[i];
    If (c Is TCustomGroupBox) Or (c Is TCustomPage) Or (c Is TCustomTabControl) Or (c Is TCustomControl) And (Not (c Is TCustomGrid)) Then Begin
      FitControls(Form, c As TWinControl);
    End;
  End;
End;

Procedure FitFormTexts(Const Form: TCustomForm);
Begin
  Form.HandleNeeded;
  Form.DisableAutoSizing;
  Try
    FitControls(Form, Form);
  Finally
    Form.EnableAutoSizing;
  End;
End;

End.
