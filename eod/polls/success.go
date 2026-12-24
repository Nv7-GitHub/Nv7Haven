package polls

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"path"
	"strings"
	"time"

	"github.com/Nv7-Github/Nv7Haven/eod/types"
	"github.com/Nv7-Github/sevcord/v2"
	"github.com/bwmarrin/discordgo"
)

func (b *Polls) pollSuccess(p *types.Poll, dg *discordgo.Session) {
	// Get news channel
	var news string
	var votecnt int
	err := b.db.QueryRow(`SELECT news, votecnt FROM config WHERE guild=$1`, p.Guild).Scan(&news, &votecnt)
	if err != nil {
		log.Println("news err", err)
		return
	}

	// Delete from DB, makes sure poll can't succeed twice
	res, err := b.db.Exec("DELETE FROM polls WHERE guild=$1 AND message=$2", p.Guild, p.Message)
	if err != nil {
		log.Println("poll delete err", err)
		return
	}
	cnt, err := res.RowsAffected()
	if err != nil || cnt == 0 {
		return
	}

	suffix := ""
	if votecnt != 0 && float32(p.Downvotes)/float32(votecnt) >= 0.3 { // Controversial
		suffix = " 🌩️"
	}
	newsFunc := func(msg string) {
		// Send
		_, err = dg.ChannelMessageSend(news, msg+suffix)
		if err != nil {
			log.Println("news err", err)
		}
	}
	imageFunc := func(msg string, image string) string {
		file, err := b.getImage(p, image, dg)
		if err != nil {
			log.Println("image download err", err)
			newsFunc(fmt.Sprintf("%s (%s)", msg, image))
			return image
		}

		// Send
		m, err := dg.ChannelMessageSendComplex(news, &discordgo.MessageSend{Content: msg + suffix, Files: []*discordgo.File{file}})
		if err != nil {
			log.Println("image upload err", err)
			newsFunc(fmt.Sprintf("%s (%s)", msg, image))
			return image
		}
		if len(m.Attachments) == 0 {
			return image
		}
		return m.Attachments[0].URL
	}

	switch p.Kind {
	case types.PollKindCombo:
		err := b.elemCreate(p, newsFunc)
		if err != nil {
			log.Println("create error", err)
		}

	case types.PollKindImage:
		err := b.elemImageSuccess(p, imageFunc)
		if err != nil {
			log.Println("image error", err)
		}

	case types.PollKindCategorize:
		err := b.categorizeSuccess(p, newsFunc)
		if err != nil {
			log.Println("categorize error", err)
		}

	case types.PollKindUncategorize:
		err := b.unCategorizeSuccess(p, newsFunc)
		if err != nil {
			log.Println("uncategorize error", err)
		}

	case types.PollKindComment:
		err := b.elemMarkSuccess(p, newsFunc)
		if err != nil {
			log.Println("comment error", err)
		}

	case types.PollKindColor:
		err := b.elemColorSuccess(p, newsFunc)
		if err != nil {
			log.Println("color error", err)
		}

	case types.PollKindCatImage:
		err := b.catImageSuccess(p, imageFunc)
		if err != nil {
			log.Println("cat image error", err)
		}

	case types.PollKindCatComment:
		err := b.catMarkSuccess(p, newsFunc)
		if err != nil {
			log.Println("cat comment error", err)
		}

	case types.PollKindCatColor:
		err := b.catColorSuccess(p, newsFunc)
		if err != nil {
			log.Println("cat color error", err)
		}

	case types.PollKindQuery:
		err := b.queryCreateSuccess(p, newsFunc)
		if err != nil {
			log.Println("query create error", err)
		}

	case types.PollKindDelQuery:
		err := b.queryDeleteSuccess(p, newsFunc)
		if err != nil {
			log.Println("query delete error", err)
		}

	case types.PollKindQueryComment:
		err := b.queryMarkSuccess(p, newsFunc)
		if err != nil {
			log.Println("query comment error", err)
		}

	case types.PollKindQueryColor:
		err := b.queryColorSuccess(p, newsFunc)
		if err != nil {
			log.Println("query color error", err)
		}

	case types.PollKindQueryImage:
		err := b.queryImageSuccess(p, imageFunc)
		if err != nil {
			log.Println("query image error", err)
		}
	}

	// Delete from channel
	err = dg.ChannelMessageDelete(p.Channel, p.Message)
	if err != nil {
		log.Println("poll message delete err", err)
	}
}

func (b *Polls) getImage(p *types.Poll, image string, dg *discordgo.Session) (*discordgo.File, error) {
	// Get new link, old one may have expired
	msg, err := dg.ChannelMessage(p.Channel, p.Message)
	if err == nil && len(msg.Embeds) > 0 && msg.Embeds[0].Thumbnail != nil && msg.Embeds[0].Thumbnail.URL != "" {
		image = msg.Embeds[0].Thumbnail.URL
	}

	// Download
	resp, err := dg.Client.Get(image)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	contentType := resp.Header.Get("Content-Type")
	if resp.StatusCode != http.StatusOK || !strings.HasPrefix(contentType, "image/") {
		return nil, fmt.Errorf("invalid image: %s, %s", resp.Status, contentType)
	}
	if resp.ContentLength > sevcord.MaxFileSize {
		return nil, errors.New("image too large")
	}
	data, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}
	return &discordgo.File{Name: path.Base(resp.Request.URL.Path), ContentType: contentType, Reader: bytes.NewReader(data)}, nil
}

func (b *Polls) pollContextMsg(p *types.Poll) string {
	return fmt.Sprintf("(Lasted **%s** • By <@%s>)", time.Since(p.CreatedOn).Round(time.Second).String(), p.Creator)
}
