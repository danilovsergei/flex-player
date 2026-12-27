.pragma library

var Home = 0;
var Library = 1;
var Collection = 2;
var MovieDetails = 3;
var SeriesDetails = 4;
var SeasonDetails = 5;
var Search = 6;
var Music = 7;
var ArtistDetails = 8;
var AlbumDetails = 9;
var PlaylistDetails = 10;

function isRootTab(tab) {
    return tab === Home || tab === Library || tab === Music;
}

function isLibrarySectionTab(tab) {
    return tab === Library
        || tab === Collection
        || tab === MovieDetails
        || tab === SeriesDetails
        || tab === SeasonDetails
        || tab === Music;
}
