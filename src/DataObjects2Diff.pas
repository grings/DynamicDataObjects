unit DataObjects2Diff;

interface

uses Classes, SysUtils, DataObjects2, System.Math;

const
  cFlagDiffSame = 0;      // two data objects are the same.
  cFlagDiffAdded = 1;     // this dataObj exists where the DiffWith does not. IE) has a new slot in this dataObj that is not in the other.
  cFlagDiffDifferent = 2; // this dataObj is also in the DiffWith, but the content is different.
  cFlagExpanded = 4;      // This flag can be used on a dataObject to show that it is or should be "expanded" in the UI when


type
  TDataObjDiffContext = class
  private
    fExcludedSlotNames: TStringList;
    FIgnoreIntegerDataTypeDifferences: boolean;
    fAddedCount: Cardinal;
    fDiffCount: Cardinal;
    procedure SetIgnoreIntegerDataTypeDifferences(const Value: boolean);
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddExcludedSlotName(aSlotName: string);
    procedure RemoveExcludedSlotname(aSlotName: string); overload;
    procedure RemoveExcludedSlotname(aSlotNameIndex: integer); overload;

    procedure Reset;
    procedure ResetStats;
    function PublishStats: string;
    // Update the flags on aDataObj based upon comparing it to aDataObj2
    function DiffDataObjects(aDataObj, aDiffDataObj: TDataObj): boolean;   // returns true if they are the SAME
    function ExcludedSlotNameCount: integer;
    function ExcludedSlotNames(aIndex: integer): string;
    function ExcludedSlotNamesIndex(aSlotName: string): integer;
    property IgnoreIntegerDataTypeDifferences: boolean read FIgnoreIntegerDataTypeDifferences write SetIgnoreIntegerDataTypeDifferences;      // If the compared slots are byte, int32 or int64, then consider them the same as long as their values are the same value.
  end;

  procedure ClearDataObjFlags(aDataObj: TDataObj);


implementation

procedure ClearDataObjFlags(aDataObj: TDataObj);
var
  i: Integer;
begin
  if assigned(aDataObj) then
  begin
    aDataObj.Flags := 0;
    // If this aDataObj is a container of child objects, clear them too.
    case aDataObj.DataType.code of
      cDataTypeFrame: begin
        for i := 0 to aDataObj.AsFrame.Count-1 do
        begin
          ClearDataObjFlags(aDataObj.AsFrame.Slots[i]);
        end;
      end;
      cDataTypeArray: begin
        for i := 0 to aDataObj.AsArray.Count-1 do
        begin
          ClearDataObjFlags(aDataObj.AsArray.Slots[i]);
        end;
      end;
      cDataTypeSparseArray: begin
        for i := 0 to aDataObj.AsSparseArray.Count-1 do
        begin
          ClearDataObjFlags(aDataObj.AsSparseArray.Slots[i]);
        end;
      end;
      cDataTypeTag: ClearDataObjFlags(aDataObj.AsTag.DataObj);
    end;
  end;
end;

{ TDataObjDiffContext }

// returns true if they are the same.
function TDataObjDiffContext.DiffDataObjects(aDataObj, aDiffDataObj: TDataObj): boolean;

  function DiffObjectID(aVal1, aVal2: TDataObjectIDData): boolean;  // returns true if the same
  var
    i: integer;
  begin
    for i := 0 to high(TDataObjectIDData) do
    begin
      result := aVal1[i] = aVal2[i];
      if not result then
        break;
    end;
  end;

  function DiffStringList(aVal1, aVal2: TDataStringList): boolean;//  returns true if the same.
  var
    i: integer;
  begin
    result := true;
    if aVal1.Count=aVal2.count then
    begin
      for i := 0 to aVal1.Count-1 do
      begin
        if aVal1.Strings[i] <> aVal2.Strings[i] then
        begin
          result := false;
          break;
        end;
      end;
    end
    else
    begin
      result := false;
    end;
  end;

  function DiffFrame(aVal1, aVal2: TDataFrame): boolean; // returns true if they are the same.
  var
    i: integer;
    lSecondSlot: TDataObj;
    lResult: boolean;
    lSlotName: string;
  begin
    // NOTE: if we have some "ExcludedSlotNames" defined, then those slots are ignored in the comparison.  So, we could have a case where one DataObj has 10
    // slots and the other has 9, but the one that has 10 includes a slot that is being ignored in the comparison, so even though the slot counts are different
    // ignoring the one means that for comparison purposes they are the same.   So, we have to count what DataObj1 has in DataObj1 and what DataObj2 has in DataObj1.

    result := true;   // start off assuming they are the same until we find a difference.
    for i := 0 to aVal1.Count-1 do
    begin
      lSlotName := aVal1.SlotName(i);
      if fExcludedSlotNames.IndexOf(lSlotName)=-1 then
      begin
        lSecondSlot := aVal2.FindSlot(lSlotName);
        lResult := DiffDataObjects(aVal1.slots[i], lSecondSlot);    // Second Slot is allowed to be nil.  Recursion happening here
        if lResult = false then  // NOTE:  we cannot break out of this loop when we get a diff because all child slots must be diffed too.
          result := false;
      end;
    end;

    if result then   // if all the slots in aVal 1 exist and are the same in aVal2, then we need to check to see if there's something in aVal2 that's not accounted for in aVal1
    begin
      for i := 0 to aVal2.count-1 do
      begin
        lSlotName := aVal2.SlotName(i);
        if fExcludedSlotNames.IndexOf(lSlotName)=-1 then
        begin
          lSecondSlot := aVal2.FindSlot(lSlotName);
          if not assigned(lSecondSlot) then
          begin
            result := false;     // a Slot exists in aVal2 that doesn't exist in aVal1, so aVal1 is different then aVal2.
            break;
          end;
        end;
      end;
    end;

  end;

  function DiffArray(aVal1, aVal2: TDataArray): boolean;
  var
    i: integer;
    lResult: boolean;
    lFirstSlot: TDataObj;
    lSecondSlot: TDataObj;
  begin
    // FINISH: compare the two arrays in that each of them may have the same slots of data contianed within them,
    // but have them in a different order.  The two arrays should be considered the same in that case, but that is really hard to do so I'm putting it off.
    result := aVal1.Count = aVal2.Count;
    for i := 0 to aVal1.Count-1 do
    begin
      lFirstSlot := aVal1.Slots[i];
      lSecondSlot := nil;
      if i<aVal2.Count then
        lSecondSlot := aVal2.Slots[i];
      lResult := DiffDataObjects(lFirstSlot, lSecondSlot);  // Second Slot is allowed to be nil.  Recursion happening here
      if lResult = false then
        result := false;
    end;
  end;

  function DiffSparseArray(aVal1, aVal2: TDataSparseArray): boolean;  // returns true if they are the same.
  var
    i: integer;
    lFirstSlot: TDataObj;
    lSecondSlot: TDataObj;
    lResult: boolean;
  begin
    // FINISH: compare the two frames in that each of them may have the same slots by slotIndex
    // but have them in a different order.  The two frames should be considered the same in that case.
    result := aVal1.Count = aVal2.Count;

    for i := 0 to aVal1.Count-1 do
    begin
      lFirstSlot := aVal1.Slots[i];
      lSecondSlot := aVal2.FindSlot(aVal1.SlotIndex(i));
      lResult := DiffDataObjects(lFirstSlot, lSecondSlot); //lSecondSlot is allowed to be nil.   // Recursion happening here
      if lResult = false then
        result := false;
    end;
  end;

  function DiffBinary(aVal1, aVal2: TDataBinary): boolean;  // returns true if they are the same
  begin
    if aVal1.Size = aVal2.size then
    begin
      result := CompareMem(aVal1.Memory, aVal2.Memory, aVal1.size);   // NOTE:  PROBLEM HERE IF THE SIZE IS OVER THE LENGTH OF INTEGER
    end
    else
      result := false;
  end;

  function DiffObject(aVal1, aVal2: TObject): boolean;
  begin
    result := aVal1=aVal2;   // FINISH - no good way to compare the content of the two TObjects yet.
  end;

  function DiffTag(aVal1, aVal2: TDataTag): boolean;  // returns true if they are the same
  begin
    result := aVal1.TagValue = aVal2.TagValue;
    if result then
      result := DiffDataObjects(aVal1.DataObj, aVal2.DataObj);   // Recursion happening here
  end;

  function DiffSingle(aVal1, aVal2: single): boolean; // returns true if they are the same
  begin
    // If both values are Nan or Inf or -Inf, we need to handle that separately because if they are then an = comparison doesn't return true.
    if (aVal1.IsNan and aVal2.IsNan) or
       (aVal1.IsPositiveInfinity and aVal2.IsPositiveInfinity) or
       (aVal1.IsNegativeInfinity and aVal2.IsNegativeInfinity) then
    begin
      result := true;
    end
    else
      result := aVal1 = aVal2;
  end;

  function DiffDouble(aVal1, aVal2: double): boolean; // returns true if they are the same
  begin
    // If both values are Nan or Inf or -Inf, we need to handle that separately because if they are then an = comparison doesn't return true.
    if (aVal1.IsNan and aVal2.IsNan) or
       (aVal1.IsPositiveInfinity and aVal2.IsPositiveInfinity) or
       (aVal1.IsNegativeInfinity and aVal2.IsNegativeInfinity) then
    begin
      result := true;
    end
    else
      result := SameValue(aVal1, aVal2);
//      result := aVal1 = aVal2;
  end;

  procedure CarryDownAddedFlag;
  var
    i: integer;
  begin
    // Carry this "added" flag down to child objects if this object is a container. If this is added, then the childern are added too.
    case aDataobj.DataType.code of
      cDataTypeFrame: begin
        for i := 0 to aDataObj.AsFrame.Count-1 do
        begin
          DiffDataObjects(aDataObj.AsFrame.Slots[i], nil);
        end;
      end;
      cDataTypeArray: begin
        for i := 0 to aDataObj.AsArray.Count-1 do
        begin
          DiffDataObjects(aDataObj.AsArray.Slots[i], nil);
        end;
      end;
      cDataTypeSparseArray: begin
        for i := 0 to aDataObj.AsSparseArray.Count-1 do
        begin
          DiffDataObjects(aDataObj.AsSparseArray.Slots[i], nil);
        end;
      end;
      cDataTypeTag: begin
        DiffDataObjects(aDataObj.AsTag.DataObj, nil);
      end;
    end;
  end;

  //    if aDataObj.dataType.code = aDiffDataObj.DataType.Code then
  function DataTypesAreConsideredTheSame: boolean;
  begin
    // returns true if the two data types are considered the same either because they are the same, or they are similar enough
    // to be considered the same given the diffing preferences.
    result := (aDataObj.dataType.code = aDiffDataObj.DataType.Code);
    if not result and FIgnoreIntegerDataTypeDifferences then
    begin
      result := ((aDataObj.DataType.Code = cDataTypeByte) or (aDataObj.DataType.Code = cDataTypeInt32) or (aDataObj.DataType.Code = cDataTypeInt64)) and
                ((aDiffDataObj.DataType.Code = cDataTypeByte) or (aDiffDataObj.DataType.Code = cDataTypeInt32) or (aDiffDataObj.DataType.Code = cDataTypeInt64));
    end;
  end;

begin
  result := true;   // start out assuming they are the same.
  if not assigned(aDataObj) then
  begin
    result := false;
    exit;
  end;

  if not assigned(aDiffDataObj) then     // aDiffDataObj is allowed to be nil, which means it's not the same as aDataObj.
  begin
    result := false;
    aDataObj.Flags := cFlagDiffAdded;    // aDataObj exists, but a corresponding aDiffDataObj does not.
    inc(fAddedCount);

    // Carry this "added" flag down to child objects if this object is a container. If this is added, then the children are added too.
    CarryDownAddedFlag;
  end
  else
  begin
//    if aDataObj.dataType.code = aDiffDataObj.DataType.Code then
    if DataTypesAreConsideredTheSame then
    begin
      case aDataObj.dataType.Code of
        cDataTypeNull: result := true;
        cDataTypeBoolean: result := aDataObj.AsBoolean = aDiffDataObj.AsBoolean;
        cDataTypeByte,
        cDataTypeInt32,
        cDataTypeInt64: result := aDataObj.AsInt64 = aDiffDataObj.AsInt64;                 // For all integer types, we do the comparison in 64bit so it works across the different possible types.
        cDataTypeSingle: result := DiffSingle(aDataObj.AsSingle, aDiffDataObj.AsSingle);
        cDataTypeDouble: result := DiffDouble(aDataObj.AsDouble, aDiffDataObj.AsDouble);
        cDataTypeDecimal128: result := true;  // FINISH
        cDataTypeDateTime: result := aDataObj.AsDateTime = aDiffDataObj.AsDateTime;
        cDataTypeUTCDateTime: result := aDataObj.AsUTCDatetime = aDiffDataObj.AsUTCDatetime;
        cDataTypeDate: result := aDataObj.AsDate = aDiffDataObj.AsDate;
        cDataTypeTime: result := aDataObj.AsTime = aDiffDataObj.AsTime;
        cDataTypeGUID: result := aDataObj.AsGUID.AsString = aDiffDataObj.AsGUID.AsString;
        cDataTypeObjectID: result := DiffObjectID(aDataObj.AsObjectID.Data, aDiffDataObj.AsObjectID.Data);
        cDataTypeString: result := aDataObj.AsString = aDiffDataObj.AsString;
        cDataTypeStringList: result := DiffStringList(aDataObj.AsStringList, aDiffDataObj.AsStringList);
        cDataTypeFrame: result := DiffFrame(aDataObj.AsFrame, aDiffDataObj.AsFrame);
        cDataTypeArray: result := DiffArray(aDataObj.AsArray, aDiffDataObj.AsArray);
        cDataTypeSparseArray: result := DiffSparseArray(aDataObj.AsSparseArray, aDiffDataObj.AsSparseArray);
        cDataTypeBinary: result := DiffBinary(aDataObj.AsBinary, aDiffDataObj.AsBinary);
        cDataTypeObject: result := DiffObject(aDataObj.AsObject, aDiffDataObj.AsObject);
        cDataTypeTag: result := DiffTag(aDataObj.AsTag, aDiffDataObj.AsTag);
      end;
    end
    else
    begin
      result := false;  // different types

      // Carry this "added" flag down to child objects if this object is a container. If this DataObject is a different type than it's pair, then any
      // children that this dataobject might have would be considered "added" as they are elements under this parent DataObj that don't exist in a pairing.
      CarryDownAddedFlag;
    end;

    if result=false then
    begin
      aDataObj.Flags := cFlagDiffDifferent;
      inc(fDiffCount);
    end;
  end;

end;

function TDataObjDiffContext.ExcludedSlotNameCount: integer;
begin
  result := fExcludedSlotNames.count;
end;

function TDataObjDiffContext.ExcludedSlotNames(aIndex: integer): string;
begin
  result := fExcludedSlotNames.strings[aIndex];
end;

function TDataObjDiffContext.ExcludedSlotNamesIndex(aSlotName: string): integer;
begin
  result := fExcludedSlotNames.IndexOf(aSlotName);
end;

function TDataObjDiffContext.PublishStats: string;
begin
  result := IntToStr(fDiffCount)+' Differences, '+InttoStr(fAddedCount)+' Adds';
end;

procedure TDataObjDiffContext.RemoveExcludedSlotname(aSlotName: string);
var
  lIndex: integer;
begin
  lIndex := fExcludedSlotNames.indexof(aSlotName);
  if lIndex >= 0 then
    fExcludedSlotNames.delete(lIndex);
end;

procedure TDataObjDiffContext.RemoveExcludedSlotname(aSlotNameIndex: integer);
begin
  fExcludedSlotNames.delete(aSlotNameIndex);
end;

procedure TDataObjDiffContext.Reset;
begin
  fExcludedSlotNames.clear;
  ResetStats;
end;

procedure TDataObjDiffContext.ResetStats;
begin
  fAddedCount:=0;
  fDiffCount:=0;
end;

procedure TDataObjDiffContext.SetIgnoreIntegerDataTypeDifferences(const Value: boolean);
begin
  FIgnoreIntegerDataTypeDifferences := Value;
end;

procedure TDataObjDiffContext.AddExcludedSlotName(aSlotName: string);
begin
  if fExcludedSlotNames.IndexOf(aSlotName)=-1 then   //prevent duplicates
    fExcludedSlotNames.add(aSlotName);
end;

constructor TDataObjDiffContext.Create;
begin
  inherited;
  fExcludedSlotNames := TStringList.create;
  fExcludedSlotNames.CaseSensitive := false;
end;

destructor TDataObjDiffContext.Destroy;
begin
  fExcludedSlotNames.free;
  inherited;
end;

end.
