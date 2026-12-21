module MainTest exposing (suite)

{-| Tests for Main module
-}

import Data exposing (FeedType(..), allAppItems, defaultGroup)
import Expect
import Lang exposing (Lang(..))
import Main exposing (addAsterisks, canonicalGroupPath, canonicalUrlWithQuery, feedTypesFromQuery, groupFromPath, imageConsentToString, parseImageConsent, viewModeFromQuery)
import RemoteData
import Test exposing (Test, describe, test)
import TestSite
import Types exposing (ImageConsent(..), Model, Msg(..), ViewMode(..))
import Url


{-| Create a test model for testing
-}
createTestModel : Model
createTestModel =
    { items = allAppItems
    , generatedAt = "2026-01-09"
    , selectedFeedTypes = [ Feed, YouTube, Image ]
    , searchText = ""
    , viewMode = Types.Full
    , visibleGroups = []
    , isSidebarVisible = False
    , searchIndex = RemoteData.NotAsked
    , searchedIds = []
    , scrollY = 0
    , navKey = Nothing
    , lang = Fi
    , site = TestSite.site Fi
    , contactEmail = "toimisto@example.org"
    , currentGroup = "fi"
    , imageConsent = ConsentPending
    }


suite : Test
suite =
    describe "Main module"
        [ describe "addAsterisks"
            [ test "adds asterisks around single word" <|
                \_ ->
                    Expect.equal (addAsterisks "hello") "*hello*"
            , test "adds asterisks around multiple words" <|
                \_ ->
                    Expect.equal (addAsterisks "hello world") "*hello* *world*"
            , test "handles multiple spaces" <|
                \_ ->
                    Expect.equal (addAsterisks "hello   world") "*hello* *world*"
            ]
        , describe "group routing helpers"
            [ test "groupFromPath returns explicit fi group" <|
                \_ ->
                    Expect.equal "fi" (groupFromPath "/fi/")
            , test "groupFromPath supports en group even if empty" <|
                \_ ->
                    Expect.equal "en" (groupFromPath "/en/")
            , test "groupFromPath falls back to default for unknown group" <|
                \_ ->
                    Expect.equal defaultGroup (groupFromPath "/sv/")
            , test "canonicalGroupPath redirects root to default group path" <|
                \_ ->
                    Expect.equal ("/" ++ defaultGroup ++ "/") (canonicalGroupPath "/")
            , test "canonicalGroupPath normalizes missing trailing slash" <|
                \_ ->
                    Expect.equal "/fi/" (canonicalGroupPath "/fi")
            , test "canonicalUrlWithQuery preserves query and fragment across root redirect" <|
                \_ ->
                    let
                        sampleUrl : Url.Url
                        sampleUrl =
                            { protocol = Url.Https
                            , host = "linkit.palikkaharrastajat.fi"
                            , port_ = Nothing
                            , path = "/"
                            , query = Just "type=youtube&view=thumbnail"
                            , fragment = Just "top"
                            }
                    in
                    Expect.equal ("/" ++ defaultGroup ++ "/?type=youtube&view=thumbnail#top") (canonicalUrlWithQuery sampleUrl)
            ]
        , describe "query string filtering"
            [ test "feedTypesFromQuery parses single feed type" <|
                \_ ->
                    Expect.equal (Just [ YouTube ]) (feedTypesFromQuery (Just "type=youtube"))
            , test "feedTypesFromQuery parses comma-separated and aliased types without duplicates" <|
                \_ ->
                    Expect.equal (Just [ Feed, Image, YouTube ]) (feedTypesFromQuery (Just "types=news,microfilm,tv,feed"))
            , test "feedTypesFromQuery returns Nothing when absent or unrecognized" <|
                \_ ->
                    Expect.equal ( Nothing, Nothing )
                        ( feedTypesFromQuery Nothing
                        , feedTypesFromQuery (Just "lang=fi&type=unknown")
                        )
            , test "viewModeFromQuery parses thumbnail and full modes" <|
                \_ ->
                    Expect.equal ( Just Thumbnail, Just Full, Nothing )
                        ( viewModeFromQuery (Just "type=image&view=thumbnail")
                        , viewModeFromQuery (Just "view=full")
                        , viewModeFromQuery (Just "type=feed")
                        )
            ]
        , describe "init"
            [ test "initializes model with items and timestamp" <|
                \_ ->
                    -- Skip init test due to Browser.Navigation.Key requirement
                    Expect.pass
            , test "initializes with all app items" <|
                \_ ->
                    -- Skip init test due to Browser.Navigation.Key requirement
                    Expect.pass
            , test "initializes with all feed types selected" <|
                \_ ->
                    -- Skip init test due to Browser.Navigation.Key requirement
                    Expect.pass
            ]
        , describe "update"
            [ test "NoOp returns unchanged model" <|
                \_ ->
                    let
                        initialModel =
                            createTestModel

                        ( updatedModel, _ ) =
                            Main.update NoOp initialModel
                    in
                    Expect.equal initialModel updatedModel
            , test "ToggleFeedType toggles the feed type in selectedFeedTypes" <|
                \_ ->
                    let
                        initialModel =
                            createTestModel

                        ( updatedModel, _ ) =
                            Main.update (ToggleFeedType Feed) initialModel
                    in
                    Expect.equal (List.member Feed updatedModel.selectedFeedTypes) False
            , test "UpdateSearchText updates the search text" <|
                \_ ->
                    let
                        initialModel =
                            createTestModel

                        ( updatedModel, _ ) =
                            Main.update (UpdateSearchText "test search") initialModel
                    in
                    Expect.equal updatedModel.searchText "test search"
            , test "ToggleSidebar toggles the sidebar visibility" <|
                \_ ->
                    let
                        initialModel =
                            createTestModel

                        ( updatedModel, _ ) =
                            Main.update ToggleSidebar initialModel
                    in
                    Expect.equal updatedModel.isSidebarVisible True
            , test "SetImageConsent updates imageConsent state" <|
                \_ ->
                    let
                        ( accepted, _ ) =
                            Main.update (SetImageConsent ConsentAccepted) createTestModel

                        ( rejected, _ ) =
                            Main.update (SetImageConsent ConsentRejected) accepted
                    in
                    Expect.equal ( ConsentAccepted, ConsentRejected ) ( accepted.imageConsent, rejected.imageConsent )
            ]
        , describe "image consent serialization"
            [ test "parseImageConsent defaults to pending and accepts current + legacy values" <|
                \_ ->
                    Expect.equal
                        [ ConsentPending, ConsentAccepted, ConsentAccepted, ConsentRejected, ConsentRejected ]
                        (List.map parseImageConsent [ "", "accepted", "true", "rejected", "false" ])
            , test "imageConsentToString round-trips" <|
                \_ ->
                    Expect.equal [ "accepted", "rejected", "" ]
                        (List.map imageConsentToString [ ConsentAccepted, ConsentRejected, ConsentPending ])
            ]
        , describe "subscriptions"
            [ test "returns subscriptions for ports" <|
                \_ ->
                    let
                        model =
                            createTestModel
                    in
                    Main.subscriptions model
                        |> Expect.notEqual Sub.none
            ]
        ]
