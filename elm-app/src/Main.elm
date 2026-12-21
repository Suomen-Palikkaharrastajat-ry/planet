module Main exposing
    ( addAsterisks
    , canonicalGroupPath
    , canonicalUrlWithQuery
    , feedTypesFromQuery
    , groupFromPath
    , imageConsentToString
    , init
    , main
    , parseImageConsent
    , subscriptions
    , update
    , viewModeFromQuery
    )

{-| Main entry point for the Palikkalinkit application

This module orchestrates the Elm application, delegating to specialized modules:

  - Types: Core type definitions
  - DateUtils: Date formatting and grouping utilities
  - View: UI rendering logic
  - Data: Feed data and types

-}

import Browser
import Browser.Navigation
import Component.Layout as Layout
import Data exposing (AppItem, FeedType(..), allAppItems, defaultGroup)
import DateUtils exposing (groupByMonth)
import Html exposing (Html)
import Http
import Json.Decode as Decode
import Json.Encode as Encode
import Lang exposing (Lang(..))
import Ports
import Process
import RemoteData
import SiteSettings
import Task
import Types exposing (ImageConsent(..), Model, Msg(..), SearchItem, ViewMode(..), ViewModel)
import Url
import View


{-| Flags passed from JavaScript containing timestamp, saved view mode, and saved selected feed types
-}
type alias Flags =
    { timestamp : String
    , viewMode : String
    , selectedFeedTypes : String
    , imageConsent : String
    , siteConfig : Decode.Value
    , requestedLang : Maybe String
    }


{-| Parse saved external-image consent string to ImageConsent.
Supports both the new string values (`accepted` / `rejected`) and legacy
`planet_consent` values (`true` / `false`). Anything else defaults to pending.
-}
parseImageConsent : String -> ImageConsent
parseImageConsent str =
    case String.toLower (String.trim str) of
        "accepted" ->
            ConsentAccepted

        "true" ->
            ConsentAccepted

        "rejected" ->
            ConsentRejected

        "false" ->
            ConsentRejected

        _ ->
            ConsentPending


{-| Convert ImageConsent to string for localStorage persistence.
-}
imageConsentToString : ImageConsent -> String
imageConsentToString consent =
    case consent of
        ConsentAccepted ->
            "accepted"

        ConsentRejected ->
            "rejected"

        ConsentPending ->
            ""


{-| Parse view mode string to ViewMode, defaulting to Full
-}
parseViewMode : String -> ViewMode
parseViewMode str =
    case str of
        "Thumbnail" ->
            Thumbnail

        _ ->
            Full


{-| Convert ViewMode to string for localStorage
-}
viewModeToString : ViewMode -> String
viewModeToString viewMode =
    case viewMode of
        Full ->
            "Full"

        Thumbnail ->
            "Thumbnail"


{-| Convert FeedType to string
-}
feedTypeToString : FeedType -> String
feedTypeToString feedType =
    case feedType of
        Feed ->
            "Feed"

        YouTube ->
            "YouTube"

        Image ->
            "Image"


{-| Parse string to FeedType, defaulting to Feed
-}
stringToFeedType : String -> FeedType
stringToFeedType str =
    case str of
        "YouTube" ->
            YouTube

        "Image" ->
            Image

        _ ->
            Feed


{-| Encode list of FeedType to JSON string
-}
encodeSelectedFeedTypes : List FeedType -> String
encodeSelectedFeedTypes feedTypes =
    feedTypes
        |> List.map feedTypeToString
        |> Encode.list Encode.string
        |> Encode.encode 0


{-| Parse a single query parameter value into a FeedType, if recognized.
-}
parseQueryFeedType : String -> Maybe FeedType
parseQueryFeedType raw =
    case String.toLower (String.trim raw) of
        "feed" ->
            Just Feed

        "feeds" ->
            Just Feed

        "blog" ->
            Just Feed

        "blogs" ->
            Just Feed

        "news" ->
            Just Feed

        "rss" ->
            Just Feed

        "atom" ->
            Just Feed

        "youtube" ->
            Just YouTube

        "video" ->
            Just YouTube

        "videos" ->
            Just YouTube

        "tv" ->
            Just YouTube

        "image" ->
            Just Image

        "images" ->
            Just Image

        "photo" ->
            Just Image

        "photos" ->
            Just Image

        "gallery" ->
            Just Image

        "flickr" ->
            Just Image

        "microfilm" ->
            Just Image

        _ ->
            Nothing


{-| Split a URL query string into decoded (key, value) pairs.
-}
parseQueryPairs : Maybe String -> List ( String, String )
parseQueryPairs maybeQuery =
    case maybeQuery of
        Nothing ->
            []

        Just query ->
            query
                |> String.split "&"
                |> List.filterMap
                    (\segment ->
                        case String.split "=" segment of
                            key :: rest ->
                                let
                                    decodedKey : String
                                    decodedKey =
                                        key
                                            |> Url.percentDecode
                                            |> Maybe.withDefault key
                                            |> String.toLower

                                    rawVal : String
                                    rawVal =
                                        String.join "=" rest

                                    decodedVal : String
                                    decodedVal =
                                        rawVal
                                            |> Url.percentDecode
                                            |> Maybe.withDefault rawVal
                                in
                                if String.isEmpty decodedKey then
                                    Nothing

                                else
                                    Just ( decodedKey, decodedVal )

                            [] ->
                                Nothing
                    )


{-| Append unique elements in order.
-}
dedupeFeedTypes : List FeedType -> List FeedType
dedupeFeedTypes types =
    List.foldl
        (\t acc ->
            if List.member t acc then
                acc

            else
                acc ++ [ t ]
        )
        []
        types


{-| Extract explicit feed type filter(s) from URL query (`?type=youtube`, `?types=feed,image`).
Returns `Nothing` when no valid type filter is present so localStorage remains the fallback.
-}
feedTypesFromQuery : Maybe String -> Maybe (List FeedType)
feedTypesFromQuery maybeQuery =
    let
        parsed : List FeedType
        parsed =
            parseQueryPairs maybeQuery
                |> List.filter (\( k, _ ) -> k == "type" || k == "types")
                |> List.concatMap (\( _, v ) -> String.split "," v)
                |> List.filterMap parseQueryFeedType
                |> dedupeFeedTypes
    in
    if List.isEmpty parsed then
        Nothing

    else
        Just parsed


{-| Extract optional view mode override from URL query (`?view=thumbnail` or `?view=full`).
-}
viewModeFromQuery : Maybe String -> Maybe ViewMode
viewModeFromQuery maybeQuery =
    parseQueryPairs maybeQuery
        |> List.filter (\( k, _ ) -> k == "view")
        |> List.filterMap
            (\( _, v ) ->
                case String.toLower (String.trim v) of
                    "thumbnail" ->
                        Just Thumbnail

                    "thumb" ->
                        Just Thumbnail

                    "compact" ->
                        Just Thumbnail

                    "grid" ->
                        Just Thumbnail

                    "full" ->
                        Just Full

                    "list" ->
                        Just Full

                    _ ->
                        Nothing
            )
        |> List.head


{-| Decode JSON string to list of FeedType
-}
decodeSelectedFeedTypes : String -> List FeedType
decodeSelectedFeedTypes str =
    case Decode.decodeString (Decode.list Decode.string) str of
        Ok strings ->
            List.map stringToFeedType strings

        Err _ ->
            [ Feed, YouTube, Image ]



-- default


{-| Decode SearchItem from JSON
-}
decodeSearchItem : Decode.Decoder SearchItem
decodeSearchItem =
    Decode.map4 SearchItem
        (Decode.field "id" Decode.string)
        (Decode.field "title" Decode.string)
        (Decode.field "description" Decode.string)
        (Decode.field "source" Decode.string)


{-| Add asterisks around each search term for wildcard matching
-}
addAsterisks : String -> String
addAsterisks text =
    text
        |> String.words
        |> List.map (\word -> "*" ++ word ++ "*")
        |> String.join " "


{-| Main program entry point
-}
main : Program Flags Model Msg
main =
    Browser.application
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        , onUrlRequest = UrlRequested
        , onUrlChange = UrlChanged
        }


{-| View function (delegate to View module)
-}
view : Model -> Browser.Document Msg
view model =
    { title =
        case model.site.metadata.author of
            Just author ->
                model.site.site.title ++ " — " ++ author

            Nothing ->
                model.site.site.title
    , body = [ View.view (modelToViewModel model) ]
    }


{-| Convert Model to ViewModel for rendering
-}
modelToViewModel : Model -> ViewModel
modelToViewModel model =
    { items = model.items
    , generatedAt = model.generatedAt
    , selectedFeedTypes = model.selectedFeedTypes
    , searchText = model.searchText
    , viewMode = model.viewMode
    , visibleGroups = model.visibleGroups
    , isSidebarVisible = model.isSidebarVisible
    , searchIndex = model.searchIndex
    , searchedIds = model.searchedIds
    , scrollY = model.scrollY
    , lang = model.lang
    , currentGroup = model.currentGroup
    , site = model.site
    , contactEmail = model.contactEmail
    , imageConsent = model.imageConsent
    }


{-| Extract group name from URL path: "/fi/" or "/fi" → "fi", "/" → defaultGroup
-}
groupFromPath : String -> String
groupFromPath path =
    case path |> String.split "/" |> List.filter (not << String.isEmpty) of
        group :: _ ->
            if isKnownGroup group then
                group

            else
                defaultGroup

        [] ->
            defaultGroup


isKnownGroup : String -> Bool
isKnownGroup group =
    List.member group Data.allGroups || List.member group [ "fi", "en" ]


canonicalGroupPath : String -> String
canonicalGroupPath path =
    "/" ++ groupFromPath path ++ "/"


{-| Build the canonical group URL while preserving any `?query` and `#fragment`.
-}
canonicalUrlWithQuery : Url.Url -> String
canonicalUrlWithQuery url =
    let
        queryPart : String
        queryPart =
            case url.query of
                Just q ->
                    if String.isEmpty q then
                        ""

                    else
                        "?" ++ q

                Nothing ->
                    ""

        fragmentPart : String
        fragmentPart =
            case url.fragment of
                Just f ->
                    if String.isEmpty f then
                        ""

                    else
                        "#" ++ f

                Nothing ->
                    ""
    in
    canonicalGroupPath url.path ++ queryPart ++ fragmentPart



-- MODEL


{-| Initialize the model with feed items, generation timestamp, and all feed types selected
-}
init : Flags -> Url.Url -> Browser.Navigation.Key -> ( Model, Cmd Msg )
init flags url navKey =
    let
        group =
            groupFromPath url.path

        settings =
            SiteSettings.fromFlags flags.requestedLang flags.siteConfig

        lang =
            settings.lang

        site =
            settings.site

        reportConfigError =
            case settings.error of
                Just problem ->
                    Ports.reportError problem

                Nothing ->
                    Cmd.none

        model =
            { items = allAppItems
            , generatedAt = flags.timestamp
            , selectedFeedTypes =
                feedTypesFromQuery url.query
                    |> Maybe.withDefault (decodeSelectedFeedTypes flags.selectedFeedTypes)
            , searchText = ""
            , viewMode =
                viewModeFromQuery url.query
                    |> Maybe.withDefault (parseViewMode flags.viewMode)
            , visibleGroups = []
            , isSidebarVisible = False
            , searchIndex = RemoteData.NotAsked
            , searchedIds = []
            , scrollY = 0
            , navKey = Just navKey
            , lang = lang
            , currentGroup = group
            , site = site
            , contactEmail =
                flags.siteConfig
                    |> Decode.decodeValue (SiteSettings.appDecoder lang (Decode.field "contact_email" Decode.string))
                    |> Result.withDefault ""
            , imageConsent = parseImageConsent flags.imageConsent
            }

        redirectCmd =
            let
                canonicalPath =
                    canonicalGroupPath url.path
            in
            if url.path /= canonicalPath then
                Browser.Navigation.replaceUrl navKey (canonicalUrlWithQuery url)

            else
                Cmd.none
    in
    ( recalculateVisibleGroups { model | visibleGroups = groupByMonth lang allAppItems }
    , Cmd.batch [ redirectCmd, Ports.setDocumentLang (Lang.toString lang), reportConfigError ]
    )



-- UPDATE


{-| Update function for the Elm Architecture
-}
update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        NoOp ->
            ( model, Cmd.none )

        ToggleFeedType feedType ->
            let
                newSelected =
                    if List.member feedType model.selectedFeedTypes then
                        List.filter ((/=) feedType) model.selectedFeedTypes

                    else
                        feedType :: model.selectedFeedTypes

                newModel =
                    { model | selectedFeedTypes = newSelected }
            in
            ( recalculateVisibleGroups newModel
            , Ports.saveSelectedFeedTypes (encodeSelectedFeedTypes newSelected)
            )

        UpdateSearchText text ->
            let
                cmd =
                    if String.isEmpty text then
                        Cmd.none

                    else
                        case model.searchIndex of
                            RemoteData.Success _ ->
                                Ports.performSearch (addAsterisks text)

                            RemoteData.NotAsked ->
                                Http.get
                                    { url = "/search-index.json"
                                    , expect = Http.expectJson OnSearchIndexFetch (Decode.list decodeSearchItem)
                                    }

                            _ ->
                                Cmd.none
            in
            ( { model
                | searchText = text
                , searchedIds =
                    if String.isEmpty text then
                        []

                    else
                        model.searchedIds
              }
            , cmd
            )

        ApplySearch ->
            ( model, Cmd.none )

        OnSearchResults ids ->
            ( { model | searchedIds = ids } |> recalculateVisibleGroups, Cmd.none )

        ToggleViewMode viewMode ->
            ( { model | viewMode = viewMode }
            , Ports.saveViewMode (viewModeToString viewMode)
            )

        SetImageConsent consent ->
            ( { model | imageConsent = consent }
            , Ports.saveImageConsent (imageConsentToString consent)
            )

        ToggleSidebar ->
            let
                newVisible =
                    not model.isSidebarVisible

                cmd =
                    if newVisible then
                        Ports.focusMobileSearch ()

                    else
                        Layout.onMenuClosed NoOp
            in
            ( { model | isSidebarVisible = newVisible }, cmd )

        OnSearchIndexFetch result ->
            let
                newModel =
                    { model | searchIndex = RemoteData.fromResult result }
            in
            ( recalculateVisibleGroups newModel, Cmd.none )

        ScrollY y ->
            ( { model | scrollY = y }, Cmd.none )

        ScrollToTop ->
            ( model, Ports.scrollToTop () )

        NavigateToSection sectionId ->
            case model.navKey of
                Just key ->
                    ( { model | isSidebarVisible = False }, Cmd.batch [ Browser.Navigation.pushUrl key ("#" ++ sectionId), Ports.scrollToElement sectionId, menuClosedCmd model ] )

                Nothing ->
                    ( { model | isSidebarVisible = False }, Cmd.batch [ Ports.scrollToElement sectionId, menuClosedCmd model ] )

        UrlRequested urlRequest ->
            case urlRequest of
                Browser.Internal url ->
                    case model.navKey of
                        Just key ->
                            if Lang.isSwitch model.lang url.query then
                                -- The language is read at startup, so switching it loads the page.
                                ( model, Browser.Navigation.load (Url.toString url) )

                            else
                                ( model, Browser.Navigation.pushUrl key (Url.toString url) )

                        Nothing ->
                            ( model, Cmd.none )

                Browser.External href ->
                    ( model, Browser.Navigation.load href )

        NavigateToGroup group ->
            case model.navKey of
                Just key ->
                    ( model, Browser.Navigation.pushUrl key ("/" ++ group ++ "/") )

                Nothing ->
                    ( model, Cmd.none )

        UrlChanged url ->
            let
                newGroup =
                    groupFromPath url.path

                canonicalPath =
                    canonicalGroupPath url.path

                nextSelectedTypes =
                    feedTypesFromQuery url.query
                        |> Maybe.withDefault model.selectedFeedTypes

                nextViewMode =
                    viewModeFromQuery url.query
                        |> Maybe.withDefault model.viewMode

                updatedModel =
                    recalculateVisibleGroups
                        { model
                            | currentGroup = newGroup
                            , selectedFeedTypes = nextSelectedTypes
                            , viewMode = nextViewMode
                        }
            in
            if url.path /= canonicalPath then
                case model.navKey of
                    Just key ->
                        ( updatedModel, Browser.Navigation.replaceUrl key (canonicalUrlWithQuery url) )

                    Nothing ->
                        ( updatedModel, Cmd.none )

            else
                ( updatedModel, Cmd.none )


recalculateVisibleGroups : Model -> Model
recalculateVisibleGroups model =
    let
        baseItems =
            if String.isEmpty model.searchText then
                model.items

            else
                List.sort model.searchedIds
                    |> List.filterMap (\idx -> List.drop idx model.items |> List.head)

        filteredItems =
            baseItems
                |> List.filter (\item -> item.itemGroup == model.currentGroup)
                |> List.filter (\item -> List.member item.itemType model.selectedFeedTypes)
    in
    { model | visibleGroups = groupByMonth model.lang filteredItems }


{-| Check if an item matches the search text (case insensitive)
-}
matchesSearch : Model -> AppItem -> Bool
matchesSearch model item =
    case ( String.isEmpty model.searchText, model.searchIndex ) of
        ( True, _ ) ->
            True

        ( False, RemoteData.Success searchItems ) ->
            let
                lowerSearch =
                    String.toLower model.searchText

                matchingIds =
                    searchItems
                        |> List.filter
                            (\si ->
                                String.contains lowerSearch (String.toLower si.title)
                                    || String.contains lowerSearch (String.toLower si.description)
                                    || String.contains lowerSearch (String.toLower si.source)
                            )
                        |> List.map .id
            in
            List.member item.itemLink matchingIds

        ( False, _ ) ->
            -- Fallback to old logic if search index not loaded
            let
                lowerSearch =
                    String.toLower model.searchText

                matches str =
                    String.contains lowerSearch (String.toLower str)
            in
            matches item.itemSourceTitle
                || matches item.itemTitle
                || (item.itemDescSnippet |> Maybe.map matches |> Maybe.withDefault False)



-- SUBSCRIPTIONS


{-| Returns focus to the menu button when a message closes an open menu as a
side effect (navigation, signing out). Otherwise focus is left inside the
closed, inert drawer and drops to the top of the page.
-}
menuClosedCmd : Model -> Cmd Msg
menuClosedCmd model =
    if model.isSidebarVisible then
        Layout.onMenuClosed NoOp

    else
        Cmd.none


{-| Subscriptions for ports
-}
subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ Layout.subscriptions { isOpen = model.isSidebarVisible, onClose = ToggleSidebar }
        , Ports.searchResults OnSearchResults
        , Ports.onScroll ScrollY
        ]
