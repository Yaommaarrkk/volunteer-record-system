module Widget.HourRecord.ParticipantField
  ( ParticipantFieldConfig
  , renderParticipantField
  ) where

import Prelude
import Data.Array as Array
import Data.Maybe (Maybe(..))
import Data.String.Common as String
import Domain.Seat (SeatPeriod, SeatPeriodId, findSeatPeriod)
import Domain.Volunteer (Volunteer, seatForPeriod)
import Domain.StageAction (StageAction)
import Halogen as H
import Halogen.HTML as HH
import Halogen.HTML.Events as HE
import Halogen.HTML.Properties as HP
import Widget.SeatPicker (renderSeatPickerLayout)
import Widget.Selection.MultiSelect (renderMultiSelect)
import Widget.SeatTable.MultiSelect (renderMultiSelectSeat)
import Widget.SeatTable.Selection (volunteerWithGrade)

type ParticipantFieldConfig action
  = { selectionTriggerLabel :: String
    , volunteers :: Array Volunteer
    , selectedParticipantIds :: Array Int
    , seatPeriods :: Array SeatPeriod
    , selectedSeatPeriod :: SeatPeriodId
    , isSeatPickerOpen :: Boolean
    , isOtherStudentsOpen :: Boolean
    , participantError :: Maybe String
    , onToggleSeatPicker :: action -- SeatPicker(懸浮窗)總開關
    , onSelectSeatPeriod :: String -> action
    , onToggleOtherParticipants :: action -- 其他學生(懸浮窗)總開關
    , onToggleDraftParticipants :: Int -> action -- 單一學生選取/取消選取
    , seatStageActions :: Array (StageAction action)
    }

renderParticipantField :: forall action slots m. ParticipantFieldConfig action -> H.ComponentHTML action slots m
renderParticipantField config =
  let
    selectedPeriod = findSeatPeriod config.seatPeriods config.selectedSeatPeriod

    volunteersWithoutSeat =
      config.volunteers
        # Array.filter
            ( \volunteer -> case seatForPeriod config.selectedSeatPeriod volunteer of
                Nothing -> true
                Just _ -> false
            )

    seatPeriodOption period =
      HH.option
        [ HP.value period.id ]
        [ HH.text period.displayNameZhTw ]

    selectedNames =
      config.volunteers
        # Array.filter (\volunteer -> Array.elem volunteer.id config.selectedParticipantIds)
        # map _.name
        # String.joinWith ", "

    itemRenderFunc student = HH.text (volunteerWithGrade student)
  in
    HH.div
      [ HP.classes
          if config.isSeatPickerOpen then
            [ HH.ClassName "seat-picker-open" ]
          else
            []
              <> if config.participantError /= Nothing then
                  [ HH.ClassName "students-field-error" ] -- 只會生效於.student-form-card
                else
                  []
      ]
      [ if config.isSeatPickerOpen then
          HH.div
            [ HP.class_ (HH.ClassName "floating-panel-backdrop")
            , HE.onClick \_ -> config.onToggleSeatPicker
            ]
            []
        else
          HH.text ""
      , HH.button
          [ HP.class_ (HH.ClassName "seat-picker-trigger")
          , HE.onClick \_ -> config.onToggleSeatPicker
          ]
          [ HH.span
              [ HP.class_ (HH.ClassName "selection-trigger-label")
              , HP.attr (HH.AttrName "title") selectedNames
              ]
              [ HH.text
                  if Array.null config.selectedParticipantIds then
                    config.selectionTriggerLabel
                  else
                    selectedNames
              ]
          ]
      , renderFieldError config.participantError
      , HH.div
          [ HP.class_ (HH.ClassName "seat-picker hour-record-seat-picker") ]
          [ HH.label
              [ HP.class_ (HH.ClassName "seat-bar") ]
              [ HH.div
                  [ HP.class_ (HH.ClassName "seat-period-select") ]
                  [ HH.span_ [ HH.text "選學期" ]
                  , HH.select
                      [ HP.value config.selectedSeatPeriod
                      , HE.onValueChange config.onSelectSeatPeriod
                      ]
                      (map seatPeriodOption config.seatPeriods)
                  ]
              , HH.div
                  [ HP.class_ (HH.ClassName "participant-unseated-dropdown") ]
                  [ HH.button
                      [ HP.class_ (HH.ClassName "participant-unseated-trigger")
                      , HE.onClick \_ -> config.onToggleOtherParticipants
                      ]
                      [ HH.span_ [ HH.text "其他學生" ]
                      , HH.span_ [ HH.text if config.isOtherStudentsOpen then "▴" else "▾" ]
                      ]
                  , if config.isOtherStudentsOpen then
                      renderMultiSelect
                        { items: volunteersWithoutSeat
                        , selectedIds: config.selectedParticipantIds
                        , itemId: _.id
                        , renderBar: HH.div_ [] -- 選項前的橫條
                        , itemRenderFunc: itemRenderFunc
                        , onToggle: config.onToggleDraftParticipants
                        , noItemsLabel: "沒有其他學生"
                        }
                    else
                      HH.text ""
                  ]
              ]
          , case selectedPeriod of
              Nothing -> HH.text "尚未設定座位學期"
              Just period ->
                renderSeatPickerLayout
                  period
                  config.seatStageActions
                  (renderMultiSelectSeat config.selectedSeatPeriod config.volunteers config.selectedParticipantIds config.onToggleDraftParticipants)
          ]
      ]

renderFieldError :: forall action slots m. Maybe String -> H.ComponentHTML action slots m
renderFieldError = case _ of
  Nothing -> HH.text ""
  Just message -> HH.span [ HP.class_ (HH.ClassName "form-error") ] [ HH.text message ]
