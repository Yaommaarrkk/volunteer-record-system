module Widget.StudentList
  ( Input
  , Output(..)
  , Slot
  , component
  ) where

import Prelude
import Data.Array as Array
import Data.Int as Int
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.String.Common as String
import Domain.Volunteer (Volunteer, ageToGradeLabel, formatUpdatedAt, getBirthday, seatForPeriod, showSeat)
import Domain.Seat (Seat, SeatPeriod, SeatPeriodId, findSeatPeriod)
import Effect.Class (class MonadEffect)
import Halogen as H
import Halogen.HTML as HH
import Halogen.HTML.Events as HE
import Halogen.HTML.Properties as HP
import Widget.OutsideClick as OutsideClick
import Widget.SeatPicker (renderSeatPickerLayout)
import Widget.SeatTable.SingleSelect (renderSingleSelectSeat)

type Slot id
  = forall query. H.Slot query Output id

type Slots :: Row Type
type Slots
  = ()

type Input
  = { volunteers :: Array Volunteer
    , seatPeriods :: Array SeatPeriod
    , isLoading :: Boolean
    , loadError :: Maybe String
    }

type State
  = { volunteers :: Array Volunteer
    , seatPeriods :: Array SeatPeriod
    , isLoading :: Boolean
    , loadError :: Maybe String
    , selectedSeatPeriod :: SeatPeriodId
    , sortMode :: SortMode
    , editingVolunteerId :: Maybe Int
    , editingField :: Maybe EditField
    , draftName :: String
    , draftAge :: Int
    , draftBirthdayMonth :: Maybe Int
    , draftBirthdayDay :: Maybe Int
    , draftSeat :: Maybe Seat
    , isSeatPickerOpen :: Boolean
    , pendingDelete :: Maybe Volunteer
    , pendingAcademicYear :: Boolean
    , openSeatPicker :: Boolean
    }

data SortMode
  = SortBySeat
  | SortByAge
  | SortByUpdatedAt
  | SortByBirthday

derive instance eqSortMode :: Eq SortMode

data EditField
  = EditingName
  | EditingAge
  | EditingSeat
  | EditingBirthday

data Action
  = Initialize
  | Receive Input
  | Retry
  | AskDelete Volunteer
  | CancelDelete
  | ConfirmDelete
  | AskAcademicYearEdit
  | CancelAcademicYearEdit
  | ConfirmAcademicYearEdit Int
  | SelectSeatPeriod SeatPeriodId
  | SelectSortMode SortMode
  | ToggleVolunteerEdit Int
  | BeginNameEdit Volunteer
  | BeginAgeEdit Volunteer
  | BeginSeatEdit Volunteer
  | BeginBirthdayEdit Volunteer
  | SetDraftName String
  | SetDraftAge String
  | SetDraftBirthdayMonth String
  | SetDraftBirthdayDay String
  | SelectDraftSeat Seat
  | ClearDraftSeat
  | OpenSeatPicker
  | CloseSeatPicker
  | CancelFieldEdit
  | SubmitName Int
  | SubmitAge Int
  | SubmitSeat Int
  | SubmitBirthday Int

data Output
  = RetryRequested
  | DeleteRequested Int
  | UpdateAcademicYearRequested Int
  | UpdateNameRequested Int String
  | UpdateAgeRequested Int Int
  | UpdateSeatRequested Int SeatPeriodId (Maybe Seat)
  | UpdateBirthdayRequested Int (Maybe Int) (Maybe Int)

component :: forall query m. MonadEffect m => H.Component query Input Output m
component =
  H.mkComponent
    { initialState:
        \input ->
          { volunteers: input.volunteers
          , seatPeriods: input.seatPeriods
          , isLoading: input.isLoading
          , loadError: input.loadError
          , selectedSeatPeriod: fromMaybe "" (map _.id (Array.head input.seatPeriods))
          , sortMode: SortBySeat
          , editingVolunteerId: Nothing
          , editingField: Nothing
          , draftName: ""
          , draftAge: 7
          , draftBirthdayMonth: Nothing
          , draftBirthdayDay: Nothing
          , draftSeat: Nothing
          , isSeatPickerOpen: false
          , pendingDelete: Nothing
          , pendingAcademicYear: false
          , openSeatPicker: false
          }
    , render
    , eval:
        H.mkEval
          H.defaultEval
            { initialize = Just Initialize
            , handleAction = handleAction
            , receive = Just <<< Receive
            }
    }

render :: forall m. State -> H.ComponentHTML Action Slots m
render state =
  HH.section
    [ HP.class_ (HH.ClassName "student-list-card") ]
    [ case state.pendingDelete of -- 懸浮視窗：刪除志工
        Nothing -> HH.text ""
        Just volunteer -> renderDeleteDialog volunteer
    , if state.pendingAcademicYear then renderAcademicYearDialog else HH.text "" -- 懸浮視窗：改學年度
    , HH.div
        [ HP.class_ (HH.ClassName "list-heading") ]
        [ HH.div_
            [ HH.h2_ [ HH.text "學生清單" ]
            , HH.p_ [ HH.text "資料來源：GET /api/volunteers" ]
            ]
        , HH.div
            [ HP.class_ (HH.ClassName "student-actions") ]
            [ HH.span
                [ HP.class_ (HH.ClassName "student-count") ]
                [ HH.text (show (Array.length state.volunteers) <> " 位學生") ]
            , HH.button
                [ HP.class_ (HH.ClassName "student-delete-button")
                , HE.onClick \_ -> AskAcademicYearEdit
                ]
                [ HH.text "修改學年" ]
            ]
        ]
    , HH.div
        [ HP.class_ (HH.ClassName "student-list-controls") ]
        [ HH.div
            [ HP.class_ (HH.ClassName "list-control-group") ]
            [ HH.span [ HP.class_ (HH.ClassName "list-control-title") ] [ HH.text "座位顯示" ]
            , HH.div
                [ HP.class_ (HH.ClassName "list-radio-options") ]
                (map (\period -> seatPeriodRadio period state.selectedSeatPeriod) state.seatPeriods)
            ]
        , HH.div
            [ HP.class_ (HH.ClassName "list-control-group") ]
            [ HH.span [ HP.class_ (HH.ClassName "list-control-title") ] [ HH.text "排序方式" ]
            , HH.div
                [ HP.class_ (HH.ClassName "list-radio-options") ]
                [ sortModeRadio "座位" SortBySeat state.sortMode
                , sortModeRadio "年齡" SortByAge state.sortMode
                , sortModeRadio "最後修改時間" SortByUpdatedAt state.sortMode
                , sortModeRadio "生日" SortByBirthday state.sortMode
                ]
            ]
        ]
    , renderVolunteerList state
    ]

seatPeriodRadio ::
  forall m.
  SeatPeriod ->
  SeatPeriodId ->
  H.ComponentHTML Action Slots m
seatPeriodRadio period selectedPeriod =
  HH.label_
    [ HH.input
        [ HP.type_ HP.InputRadio
        , HP.name "student-seat-period"
        , HP.checked (period.id == selectedPeriod)
        , HE.onChange \_ -> SelectSeatPeriod period.id
        ]
    , HH.text period.displayNameZhTw
    ]

sortModeRadio ::
  forall m.
  String ->
  SortMode ->
  SortMode ->
  H.ComponentHTML Action Slots m
sortModeRadio label sortMode selectedSortMode =
  HH.label_
    [ HH.input
        [ HP.type_ HP.InputRadio
        , HP.name "student-list-sort-mode"
        , HP.checked (sortMode == selectedSortMode)
        , HE.onChange \_ -> SelectSortMode sortMode
        ]
    , HH.text label
    ]

renderVolunteerList :: forall m. State -> H.ComponentHTML Action Slots m
renderVolunteerList state
  | state.isLoading = HH.div [ HP.class_ (HH.ClassName "list-status") ] [ HH.text "正在載入學生資料…" ]
  | Just message <- state.loadError =
    HH.div
      [ HP.class_ (HH.ClassName "list-status list-error") ]
      [ HH.p_ [ HH.text message ]
      , HH.button
          [ HP.class_ (HH.ClassName "list-retry-button")
          , HE.onClick \_ -> Retry
          ]
          [ HH.text "重新請求" ]
      ]
  | Array.null state.volunteers = HH.div [ HP.class_ (HH.ClassName "list-status") ] [ HH.text "目前沒有學生資料。" ]
  | otherwise =
    HH.div
      [ HP.classes
          ( [ HH.ClassName "student-table-scroll" ]
              <> if state.isSeatPickerOpen then
                  [ HH.ClassName "seat-picker-active" ]
                else
                  []
          )
      ]
      [ HH.table
          [ HP.class_ (HH.ClassName "student-table") ]
          [ HH.thead_
              [ HH.tr_
                  [ HH.th_ [ HH.text "編號" ]
                  , HH.th_ [ HH.text "姓名" ]
                  , HH.th_ [ HH.text "年級" ]
                  , HH.th_ [ HH.text "生日" ]
                  , HH.th_ [ HH.text "座位" ]
                  , HH.th_ [ HH.text "操作" ]
                  , HH.th_ [ HH.text "修改時間" ]
                  ]
              ]
          , HH.tbody_
              (map (renderVolunteer state) (sortedVolunteers state))
          ]
      ]

sortedVolunteers :: State -> Array Volunteer
sortedVolunteers state = Array.sortBy (compareVolunteers state.sortMode state.selectedSeatPeriod) state.volunteers

compareVolunteers :: SortMode -> SeatPeriodId -> Volunteer -> Volunteer -> Ordering
compareVolunteers sortMode period left right = case sortMode of
  SortBySeat ->
    withNameFallback
      (compareMaybeSeat (seatForPeriod period left) (seatForPeriod period right))
      left
      right
  SortByAge -> withNameFallback (compare left.age right.age) left right
  SortByUpdatedAt -> withNameFallback (compare right.updatedAt left.updatedAt) left right
  SortByBirthday -> withNameFallback (compare (getBirthday left) (getBirthday right)) left right

withNameFallback :: Ordering -> Volunteer -> Volunteer -> Ordering
withNameFallback ordering left right = case ordering of
  EQ -> compare left.name right.name
  _ -> ordering

compareMaybeSeat :: Maybe { row :: Int, col :: Int } -> Maybe { row :: Int, col :: Int } -> Ordering
compareMaybeSeat left right = case left, right of
  Nothing, Nothing -> EQ
  Nothing, Just _ -> GT
  Just _, Nothing -> LT
  Just leftSeat, Just rightSeat -> case compare leftSeat.row rightSeat.row of
    EQ -> compare leftSeat.col rightSeat.col
    ordering -> ordering

renderVolunteer :: forall m. State -> Volunteer -> H.ComponentHTML Action Slots m
renderVolunteer state volunteer =
  let
    isEditing = state.editingVolunteerId == Just volunteer.id

    updatedAt = formatUpdatedAt volunteer.updatedAt
  in
    HH.tr_
      [ HH.td_ [ HH.text (show volunteer.id) ]
      , renderNameCell state isEditing volunteer
      , renderAgeCell state isEditing volunteer
      , renderBirthdayCell state isEditing volunteer
      , renderSeatCell state isEditing volunteer
      , HH.td_
          [ HH.div
              [ HP.class_ (HH.ClassName "student-row-actions") ]
              [ HH.button
                  [ HP.class_ (HH.ClassName "student-edit-button")
                  , HE.onClick \_ -> ToggleVolunteerEdit volunteer.id
                  ]
                  [ HH.text if isEditing then "完成" else "修改" ]
              , HH.button
                  [ HP.class_ (HH.ClassName "student-delete-button")
                  , HE.onClick \_ -> AskDelete volunteer
                  ]
                  [ HH.text "刪除" ]
              ]
          ]
      , HH.td_
          [ HH.div
              [ HP.class_ (HH.ClassName "student-updated-at") ]
              [ HH.span_ [ HH.text updatedAt.date ]
              , HH.span_ [ HH.text updatedAt.time ]
              ]
          ]
      ]

renderNameCell :: forall m. State -> Boolean -> Volunteer -> H.ComponentHTML Action Slots m
renderNameCell state isEditing volunteer =
  HH.td_
    if isEditing && isEditingField EditingName state.editingField then
      [ HH.div
          [ HP.class_ (HH.ClassName "student-inline-editor") ]
          [ HH.input
              [ HP.class_ (HH.ClassName "student-inline-input")
              , HP.type_ HP.InputText
              , HP.value state.draftName
              , HE.onValueInput SetDraftName
              ]
          , renderEditActions "姓名" (SubmitName volunteer.id)
          ]
      ]
    else
      [ HH.div
          [ HP.class_ (HH.ClassName "student-editable-value") ]
          [ HH.strong_ [ HH.text volunteer.name ]
          , if isEditing then
              editIconButton "姓名" (BeginNameEdit volunteer)
            else
              HH.text ""
          ]
      ]

renderAgeCell :: forall m. State -> Boolean -> Volunteer -> H.ComponentHTML Action Slots m
renderAgeCell state isEditing volunteer =
  HH.td_
    if isEditing && isEditingField EditingAge state.editingField then
      [ HH.div
          [ HP.class_ (HH.ClassName "student-inline-editor") ]
          [ HH.select
              [ HP.class_ (HH.ClassName "student-inline-input")
              , HP.value (show state.draftAge)
              , HE.onValueChange SetDraftAge
              ]
              ( map
                  ( \age ->
                      HH.option
                        [ HP.value (show age) ]
                        [ HH.text (ageToGradeLabel age) ]
                  )
                  (Array.range 5 15)
              )
          , renderEditActions "年級" (SubmitAge volunteer.id)
          ]
      ]
    else
      [ HH.div
          [ HP.class_ (HH.ClassName "student-editable-value") ]
          [ HH.text (ageToGradeLabel volunteer.age)
          , if isEditing then
              editIconButton "年級" (BeginAgeEdit volunteer)
            else
              HH.text ""
          ]
      ]

renderBirthdayCell :: forall m. State -> Boolean -> Volunteer -> H.ComponentHTML Action Slots m
renderBirthdayCell state isEditing volunteer =
  HH.td_
    if isEditing && isEditingField EditingBirthday state.editingField then
      [ HH.div
          [ HP.class_ (HH.ClassName "student-inline-editor") ]
          [ HH.input
              [ HP.class_ (HH.ClassName "student-inline-input")
              , HP.type_ HP.InputNumber
              , HP.attr (HH.AttrName "min") "1"
              , HP.attr (HH.AttrName "max") "12"
              , HP.placeholder "月"
              , HP.value (maybe "" show state.draftBirthdayMonth)
              , HE.onValueChange SetDraftBirthdayMonth
              ]
          , HH.input
              [ HP.class_ (HH.ClassName "student-inline-input")
              , HP.type_ HP.InputNumber
              , HP.attr (HH.AttrName "min") "1"
              , HP.attr (HH.AttrName "max") "31"
              , HP.placeholder "日"
              , HP.value (maybe "" show state.draftBirthdayDay)
              , HE.onValueChange SetDraftBirthdayDay
              ]
          , renderEditActions "生日" (SubmitBirthday volunteer.id)
          ]
      ]
    else
      [ HH.div
          [ HP.class_ (HH.ClassName "student-editable-value") ]
          [ HH.text (formatBirthday volunteer.birthdayMonth volunteer.birthdayDay)
          , if isEditing then
              editIconButton "生日" (BeginBirthdayEdit volunteer)
            else
              HH.text ""
          ]
      ]

formatBirthday :: Maybe Int -> Maybe Int -> String
formatBirthday month day = case month, day of
  Just birthdayMonth, Just birthdayDay -> show birthdayMonth <> "/" <> show birthdayDay
  _, _ -> "-"

parseOptionalInt :: String -> Maybe Int
parseOptionalInt value
  | String.trim value == "" = Nothing
  | otherwise = Int.fromString value

renderSeatCell :: forall m. State -> Boolean -> Volunteer -> H.ComponentHTML Action Slots m
renderSeatCell state isEditing volunteer =
  HH.td_
    if isEditing && isEditingField EditingSeat state.editingField then
      [ HH.div
          [ HP.class_ (HH.ClassName "student-seat-editor") ]
          [ if state.isSeatPickerOpen then
              HH.div
                [ HP.class_ (HH.ClassName "floating-panel-backdrop")
                , HE.onClick \_ -> CloseSeatPicker
                ]
                []
            else
              HH.text ""
          , HH.div
              [ HP.class_ (HH.ClassName "student-inline-editor") ]
              [ HH.div
                  [ HP.classes
                      ( if state.openSeatPicker then
                          [ HH.ClassName "seat-picker-open" ]
                        else
                          []
                      )
                  ]
                  [ if state.openSeatPicker then
                      HH.div
                        [ HP.class_ (HH.ClassName "floating-panel-backdrop")
                        , HE.onClick \_ -> CloseSeatPicker
                        ]
                        []
                    else
                      HH.text ""
                  , HH.button
                      [ HP.class_ (HH.ClassName "student-seat-picker-trigger")
                      , HE.onClick \_ -> OpenSeatPicker
                      ]
                      [ HH.text (showSeat state.draftSeat) ]
                  , renderEditActions "座位" (SubmitSeat volunteer.id)
                  ]
              ]
          , if state.isSeatPickerOpen then
              case findSeatPeriod state.seatPeriods state.selectedSeatPeriod of
                Just period -> renderSeatPicker state.draftSeat period
                Nothing -> HH.text ""
            else
              HH.text ""
          ]
      ]
    else
      [ HH.div
          [ HP.class_ (HH.ClassName "student-editable-value") ]
          [ HH.text (showSeat (seatForPeriod state.selectedSeatPeriod volunteer))
          , if isEditing then
              editIconButton "座位" (BeginSeatEdit volunteer)
            else
              HH.text ""
          ]
      ]

isEditingField :: EditField -> Maybe EditField -> Boolean
isEditingField expected = case _ of
  Just EditingName -> case expected of
    EditingName -> true
    _ -> false
  Just EditingAge -> case expected of
    EditingAge -> true
    _ -> false
  Just EditingSeat -> case expected of
    EditingSeat -> true
    _ -> false
  Just EditingBirthday -> case expected of
    EditingBirthday -> true
    _ -> false
  Nothing -> false

editIconButton :: forall m. String -> Action -> H.ComponentHTML Action Slots m
editIconButton field action = iconButton ("編輯" <> field) "✎" "student-field-edit-button" action

renderEditActions :: forall m. String -> Action -> H.ComponentHTML Action Slots m
renderEditActions field submitAction =
  HH.span
    [ HP.class_ (HH.ClassName "student-edit-actions") ]
    [ iconButton ("取消修改" <> field) "↻" "student-edit-cancel-button" CancelFieldEdit
    , iconButton ("送出修改" <> field) "✓" "student-edit-submit-button" submitAction
    ]

iconButton :: forall m. String -> String -> String -> Action -> H.ComponentHTML Action Slots m
iconButton label icon className action =
  HH.button
    [ HP.class_ (HH.ClassName className)
    , HP.attr (HH.AttrName "aria-label") label
    , HP.attr (HH.AttrName "title") label
    , HE.onClick \_ -> action
    ]
    [ HH.text icon ]

renderSeatPicker :: forall m. Maybe Seat -> SeatPeriod -> H.ComponentHTML Action Slots m
renderSeatPicker selectedSeat period =
  HH.div
    [ HP.class_ (HH.ClassName "table-seat-picker") ]
    [ renderSeatPickerLayout
        period
        [ { action: ClearDraftSeat
          , btnLabel: "清除"
          , class_: Just "seat-clear-button"
          }
        ]
        (renderSingleSelectSeat selectedSeat SelectDraftSeat)
    ]

renderDeleteDialog :: forall m. Volunteer -> H.ComponentHTML Action Slots m
renderDeleteDialog volunteer =
  HH.div_
    [ HH.div
        [ HP.class_ (HH.ClassName "delete-confirm-backdrop") ]
        []
    , HH.div
        [ HP.class_ (HH.ClassName "delete-confirm-dialog")
        , HP.attr (HH.AttrName "role") "dialog"
        , HP.attr (HH.AttrName "aria-modal") "true"
        , HP.attr (HH.AttrName "aria-labelledby") "delete-confirm-title"
        ]
        [ HH.h3
            [ HP.id "delete-confirm-title" ]
            [ HH.text "確認刪除學生" ]
        , HH.p_
            [ HH.text
                ( "確定要刪除「"
                    <> volunteer.name
                    <> "」（編號 "
                    <> show volunteer.id
                    <> "）嗎？"
                )
            ]
        , HH.div
            [ HP.class_ (HH.ClassName "delete-confirm-actions") ]
            [ HH.button
                [ HP.class_ (HH.ClassName "delete-confirm-cancel")
                , HE.onClick \_ -> CancelDelete
                ]
                [ HH.text "取消" ]
            , HH.button
                [ HP.class_ (HH.ClassName "delete-confirm-submit")
                , HE.onClick \_ -> ConfirmDelete
                ]
                [ HH.text "確認刪除" ]
            ]
        ]
    ]

renderAcademicYearDialog :: forall m. H.ComponentHTML Action Slots m
renderAcademicYearDialog =
  HH.div_
    [ HH.div
        [ HP.class_ (HH.ClassName "delete-confirm-backdrop") ]
        []
    , HH.div
        [ HP.class_ (HH.ClassName "delete-confirm-dialog")
        , HP.attr (HH.AttrName "role") "dialog"
        , HP.attr (HH.AttrName "aria-modal") "true"
        , HP.attr (HH.AttrName "aria-labelledby") "delete-confirm-title"
        ]
        [ HH.h3
            [ HP.id "delete-confirm-title" ]
            [ HH.text "警告！修改學年度將修改所有學生年齡" ]
        , HH.p_ [ HH.text "所有學生年齡：" ]
        , HH.div
            [ HP.class_ (HH.ClassName "delete-confirm-actions") ]
            [ HH.button
                [ HP.class_ (HH.ClassName "delete-confirm-cancel")
                , HE.onClick \_ -> CancelAcademicYearEdit
                ]
                [ HH.text "取消" ]
            , HH.button
                [ HP.class_ (HH.ClassName "delete-confirm-submit")
                , HE.onClick \_ -> ConfirmAcademicYearEdit 1
                ]
                [ HH.text "+1" ]
            , HH.button
                [ HP.class_ (HH.ClassName "delete-confirm-submit")
                , HE.onClick \_ -> ConfirmAcademicYearEdit (-1)
                ]
                [ HH.text "-1" ]
            ]
        ]
    ]

handleAction ::
  forall m.
  MonadEffect m =>
  Action ->
  H.HalogenM State Action Slots Output m Unit
handleAction = case _ of
  Initialize -> void $ H.subscribe (CloseSeatPicker <$ OutsideClick.outsideClickEmitter ".student-seat-editor")
  Receive input ->
    H.modify_ \state ->
      state
        { volunteers = input.volunteers
        , seatPeriods = input.seatPeriods
        , selectedSeatPeriod =
          if Array.any (\period -> period.id == state.selectedSeatPeriod) input.seatPeriods then
            state.selectedSeatPeriod
          else
            fromMaybe "" (map _.id (Array.head input.seatPeriods))
        , isLoading = input.isLoading
        , loadError = input.loadError
        }
  Retry -> H.raise RetryRequested
  AskDelete volunteer ->
    H.modify_
      _
        { pendingDelete = Just volunteer
        , isSeatPickerOpen = false
        }
  CancelDelete -> H.modify_ _ { pendingDelete = Nothing }
  ConfirmDelete -> do
    state <- H.get
    case state.pendingDelete of
      Nothing -> pure unit
      Just volunteer -> do
        H.modify_ _ { pendingDelete = Nothing }
        H.raise (DeleteRequested volunteer.id)
  AskAcademicYearEdit ->
    H.modify_
      _
        { pendingAcademicYear = true
        }
  CancelAcademicYearEdit -> H.modify_ _ { pendingAcademicYear = false }
  ConfirmAcademicYearEdit delta -> do
    H.modify_ _ { pendingAcademicYear = false }
    H.raise (UpdateAcademicYearRequested delta)
  SelectSeatPeriod period ->
    H.modify_
      _
        { selectedSeatPeriod = period
        , editingField = Nothing
        , isSeatPickerOpen = false
        }
  SelectSortMode sortMode -> H.modify_ _ { sortMode = sortMode }
  ToggleVolunteerEdit id ->
    H.modify_ \state ->
      if state.editingVolunteerId == Just id then
        state { editingVolunteerId = Nothing, editingField = Nothing, isSeatPickerOpen = false }
      else
        state { editingVolunteerId = Just id, editingField = Nothing, isSeatPickerOpen = false }
  BeginNameEdit volunteer ->
    H.modify_
      _
        { editingVolunteerId = Just volunteer.id
        , editingField = Just EditingName
        , draftName = volunteer.name
        , isSeatPickerOpen = false
        }
  BeginAgeEdit volunteer ->
    H.modify_
      _
        { editingVolunteerId = Just volunteer.id
        , editingField = Just EditingAge
        , draftAge = volunteer.age
        , isSeatPickerOpen = false
        }
  BeginSeatEdit volunteer -> do
    state <- H.get
    H.modify_
      _
        { editingVolunteerId = Just volunteer.id
        , editingField = Just EditingSeat
        , draftSeat = seatForPeriod state.selectedSeatPeriod volunteer
        , isSeatPickerOpen = true
        }
  BeginBirthdayEdit volunteer ->
    H.modify_
      _
        { editingVolunteerId = Just volunteer.id
        , editingField = Just EditingBirthday
        , draftBirthdayMonth = volunteer.birthdayMonth
        , draftBirthdayDay = volunteer.birthdayDay
        , isSeatPickerOpen = false
        }
  SetDraftName name -> H.modify_ _ { draftName = name }
  SetDraftAge value -> case Int.fromString value of
    Nothing -> pure unit
    Just age -> H.modify_ _ { draftAge = age }
  SetDraftBirthdayMonth value -> H.modify_ _ { draftBirthdayMonth = parseOptionalInt value }
  SetDraftBirthdayDay value -> H.modify_ _ { draftBirthdayDay = parseOptionalInt value }
  SelectDraftSeat seat -> H.modify_ _ { draftSeat = Just seat, isSeatPickerOpen = false }
  ClearDraftSeat -> H.modify_ _ { draftSeat = Nothing, isSeatPickerOpen = false }
  OpenSeatPicker -> H.modify_ _ { isSeatPickerOpen = true }
  CloseSeatPicker -> H.modify_ _ { isSeatPickerOpen = false }
  CancelFieldEdit -> H.modify_ _ { editingField = Nothing, isSeatPickerOpen = false }
  SubmitName id -> do
    state <- H.get
    let
      name = String.trim state.draftName
    H.raise (UpdateNameRequested id name)
    H.modify_ _ { editingField = Nothing, isSeatPickerOpen = false }
  SubmitAge id -> do
    state <- H.get
    H.raise (UpdateAgeRequested id state.draftAge)
    H.modify_ _ { editingField = Nothing, isSeatPickerOpen = false }
  SubmitSeat id -> do
    state <- H.get
    when (state.selectedSeatPeriod /= "")
      $ H.raise (UpdateSeatRequested id state.selectedSeatPeriod state.draftSeat)
    H.modify_ _ { editingField = Nothing, isSeatPickerOpen = false }
  SubmitBirthday id -> do
    state <- H.get
    H.raise (UpdateBirthdayRequested id state.draftBirthdayMonth state.draftBirthdayDay)
    H.modify_ _ { editingField = Nothing, isSeatPickerOpen = false }
