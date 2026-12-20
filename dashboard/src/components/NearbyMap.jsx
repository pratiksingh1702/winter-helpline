import React from 'react';
import { MapContainer, TileLayer, CircleMarker, Popup } from 'react-leaflet';

const LUDHIANA_CENTER = [30.901, 75.8573];

export default function NearbyMap({ tickets, selectedId, onSelect }) {
  const mappable = tickets.filter((t) => t.approx_lat != null && t.approx_lon != null);
  const center =
    mappable.length > 0 ? [mappable[0].approx_lat, mappable[0].approx_lon] : LUDHIANA_CENTER;

  return (
    <div className="map-box">
      <MapContainer center={center} zoom={12} style={{ height: '100%', width: '100%' }}>
        <TileLayer
          attribution="&copy; OpenStreetMap contributors"
          url="https://tile.openstreetmap.org/{z}/{x}/{y}.png"
        />
        {mappable.map((t) => {
          const isSelected = t.ticket_id === selectedId;
          const isUrgent = t.urgency === 'LIFE_THREATENING' || t.urgency === 'HIGH';
          return (
            <CircleMarker
              key={t.ticket_id}
              center={[t.approx_lat, t.approx_lon]}
              radius={isSelected ? 12 : 9}
              pathOptions={{
                color: '#ffffff',
                weight: 2,
                fillColor: isUrgent ? '#e11d48' : '#4f46e5',
                fillOpacity: 0.9,
              }}
              eventHandlers={{
                click: () => onSelect(t.ticket_id),
              }}
            >
              <Popup>
                <strong>{t.need_type || 'NEED'}</strong>
                <br />
                {t.location_text || 'Approximate area'}
                <br />
                Urgency: {t.urgency}
              </Popup>
            </CircleMarker>
          );
        })}
      </MapContainer>
    </div>
  );
}
